import SwiftUI

/// A camera, and optionally a moment to start at.
struct CameraDestination: Hashable {
    let camera: Camera
    var at: Milliseconds?
}

/// The live video of a camera with its timeline below: moving along that shows what was recorded.
struct CameraScreen: View {
    let api: BeaconAPI
    @State private var destination: CameraDestination

    init(_ destination: CameraDestination, api: BeaconAPI) {
        self.api = api
        _destination = State(initialValue: destination)
    }

    var body: some View {
        CameraContent(destination, api: api) { destination = $0 }
            .id(destination.camera.id)
    }
}

private struct CameraContent: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.horizontalSizeClass) private var widthClass
    @Environment(\.verticalSizeClass) private var heightClass
    @Environment(CamerasModel.self) private var cameras
    @Environment(EventsStore.self) private var events

    @State private var model: CameraModel
    @State private var showsOverlay = true
    @State private var isFull = false
    @State private var showsSettings = false
    @State private var showsDays = false
    @State private var export: VideoExportRequest?
    /// Beside and below the video, in a wide window.
    @AppStorage("cameraShowsEvents") private var showsEvents = true
    @AppStorage("cameraShowsTimeline") private var showsTimeline = true
    private let onSwitch: (CameraDestination) -> Void

    init(_ destination: CameraDestination, api: BeaconAPI, onSwitch: @escaping (CameraDestination) -> Void) {
        _model = State(initialValue: CameraModel(camera: destination.camera, api: api, at: destination.at))
        self.onSwitch = onSwitch
    }

    /// An iPhone on its side has only room for the video.
    private var fillsScreen: Bool { isFull || heightClass == .compact }
    /// On an iPad only what the video needs stays on it, all of the time.
    private var isLarge: Bool { widthClass == .regular && heightClass == .regular }

    var body: some View {
        ZStack {
            GeometryReader { geometry in
                let isWide = !fillsScreen && isLarge && geometry.size.width > geometry.size.height
                let video = isWide ? wideVideo(in: geometry.size) : nil
                // The video stays the same view in all of them, so that it goes on.
                VStack(spacing: 0) {
                    HStack(alignment: .top, spacing: Self.edge) {
                        stage
                            .clipShape(RoundedRectangle(cornerRadius: isWide ? 16 : 0, style: .continuous))
                            .frame(width: video?.width, height: video?.height)
                            .frame(maxHeight: fillsScreen || isWide ? nil : geometry.size.width * 9 / 16)
                        if isWide, showsEvents { visits }
                    }
                    .padding(.horizontal, isWide ? Self.edge : 0)
                    if isWide {
                        Spacer(minLength: 0)
                        widePanel
                    } else if !fillsScreen {
                        panel
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .toolbar { if isWide { panelButtons } }
            }
            .background(fillsScreen ? Color.black : Color(.systemBackground))
            .ignoresSafeArea(edges: fillsScreen ? .all : [])

            if fillsScreen {
                if isLarge {
                    largeFullScreen
                } else {
                    fullScreenOverlay
                }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(fillsScreen ? .hidden : .visible, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .toolbar { toolbar }
        .statusBarHidden(fillsScreen)
        .persistentSystemOverlays(fillsScreen ? .hidden : .automatic)
        .sheet(isPresented: $showsSettings) { CameraSettingsView(camera: model.camera, api: model.api) }
        .sheet(isPresented: $showsDays) {
            DayPicker(at: model.at, from: model.oldest, to: model.now) { model.go(to: $0) }
        }
        .sheet(item: $export) { VideoExportView($0, api: model.api) }
        .task { await model.history.run() }
        .task(id: model.days) { await model.history.run(days: model.days) }
        .task {
            while !Task.isCancelled {
                model.tick()
                try? await Task.sleep(for: .seconds(1))
            }
        }
        .task(id: "\(showsOverlay)-\(fillsScreen)") {
            guard showsOverlay else { return }
            try? await Task.sleep(for: .seconds(4))
            if !Task.isCancelled { withAnimation { showsOverlay = false } }
        }
        .onChange(of: model.history.clips, initial: true) { model.loaded() }
        .onChange(of: model.history.state) { model.loaded() }
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            model.appear()
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            model.close()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { model.appear() } else if phase == .background { model.disappear() }
        }
        .sensoryFeedback(.selection, trigger: model.mode)
    }

    // MARK: a wide window

    private static let edge: CGFloat = 16
    private static let transportHeight: CGFloat = 56

    /// As large as what is open leaves room for.
    private func wideVideo(in size: CGSize) -> CGSize {
        let below = Self.transportHeight + Self.edge
            + (showsTimeline ? TimelineAcross.height(showsPictures: showsEvents) + 8 : 0)
        let beside = showsEvents ? WallLayout.eventsWidth + Self.edge : 0
        let width = max(0, min(size.width - 2 * Self.edge - beside, (size.height - below) * 16 / 9))
        return CGSize(width: width, height: width * 9 / 16)
    }

    private var visits: some View {
        let found = Array(events.events.lazy.filter { $0.camera == model.camera.id }.prefix(60))
        return VStack(alignment: .leading, spacing: 4) {
            Text("Events").font(.title3.bold()).padding(.horizontal, 6).accessibilityAddTraits(.isHeader)
            if found.isEmpty {
                Text("Nobody was there lately.").font(.subheadline).foregroundStyle(.secondary).padding(6)
            }
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(found, id: \.key) { event in
                        Button { model.go(to: event) } label: {
                            EventRow(event: event, detail: event.isNow() ? "Still there" : Format.length(event.end - event.start),
                                     api: model.api, isShown: model.isShowing(event))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var widePanel: some View {
        VStack(spacing: 0) {
            Group {
                if model.selection != nil {
                    selectionBar
                } else {
                    Transport(model: model) { dayButton } trailing: { eventButtons(isWide: true) }
                }
            }
            .padding(.horizontal, Self.edge)
            .frame(height: Self.transportHeight)
            if showsTimeline {
                Group {
                    if model.history.state == .ready, model.history.clips.isEmpty {
                        Text("Nothing recorded yet").foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        TimelineAcross(model: model, showsPictures: showsEvents)
                            .overlay { if model.history.state == .loading { ProgressView() } }
                    }
                }
                .frame(height: TimelineAcross.height(showsPictures: showsEvents))
                .padding(.bottom, 8)
            }
        }
        .background(Color(.secondarySystemBackground))
    }

    @ToolbarContentBuilder private var panelButtons: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            Button { withAnimation { showsTimeline.toggle() } } label: {
                Label(showsTimeline ? "Hide timeline" : "Show timeline", systemImage: "rectangle.bottomthird.inset.filled")
            }
            .tint(showsTimeline ? .beacon : .secondary)
            // What is chosen is on the timeline.
            .disabled(model.selection != nil)
            Button { withAnimation { showsEvents.toggle() } } label: {
                Label(showsEvents ? "Hide events" : "Show events", systemImage: "sidebar.right")
            }
            .tint(showsEvents ? .beacon : .secondary)
        }
    }

    // MARK: the video

    private var stage: some View {
        VideoStage(model: model, poster: LatestPictures.shared[model.camera]) {
            withAnimation { showsOverlay.toggle() }
        }
        .overlay { if let gone { Gone(since: gone.since, isLarge: true) } }
        .overlay { message }
        .overlay(alignment: .topLeading) { if !fillsScreen { badge.padding(10) } }
        .overlay(alignment: .bottomTrailing) {
            if !fillsScreen, showsOverlay || isLarge {
                Button { withAnimation { isFull = true; showsOverlay = true } } label: {
                    Image(systemName: "arrow.up.left.and.arrow.down.right").modifier(OverVideo())
                }
                .accessibilityLabel("Full screen")
                .padding(8)
            }
        }
        .overlay(alignment: .top) { if !fillsScreen { moving.padding(.top, 10) } }
        .overlay(alignment: .bottomLeading) {
            if !fillsScreen, model.camera.canMove, model.mode == .live {
                Button { withAnimation { model.mover.toggle() } } label: {
                    Image(systemName: "arrow.up.and.down.and.arrow.left.and.right")
                        .modifier(OverVideo(isOn: model.mover.isOn))
                }
                .accessibilityLabel("Move the camera")
                .accessibilityAddTraits(model.mover.isOn ? .isSelected : [])
                .padding(8)
            }
        }
        .overlay(alignment: .bottom) {
            if !fillsScreen, model.mover.isOn, model.mode == .live {
                MovePad(mover: model.mover, buttonSize: isLarge ? 40 : 34)
                    .padding(.bottom, 8)
                    .transition(.opacity)
            }
        }
    }

    /// The moment and the way back, and the rest after a tap.
    private var largeFullScreen: some View {
        Color.clear.aspectRatio(16 / 9, contentMode: .fit)
            .overlay(alignment: .topLeading) { fullScreenBadge }
            .overlay(alignment: .top) { moving }
            .overlay(alignment: .bottomLeading) {
                if model.camera.canMove, model.mode == .live, showsOverlay || model.mover.isOn {
                    Button { withAnimation { model.mover.toggle() } } label: {
                        Image(systemName: "arrow.up.and.down.and.arrow.left.and.right")
                            .modifier(FullScreenButton(isOn: model.mover.isOn))
                    }
                    .accessibilityLabel("Move the camera")
                    .accessibilityAddTraits(model.mover.isOn ? .isSelected : [])
                }
            }
            .overlay(alignment: .bottomTrailing) {
                Button { withAnimation { isFull = false } } label: {
                    Image(systemName: "arrow.down.right.and.arrow.up.left").modifier(FullScreenButton())
                }
                .accessibilityLabel("Leave full screen")
            }
            .overlay(alignment: .bottom) {
                VStack(spacing: 10) {
                    if model.mover.isOn, model.mode == .live {
                        MovePad(mover: model.mover, buttonSize: 40).transition(.opacity)
                    }
                    if showsOverlay {
                        floatingTransport.transition(.opacity)
                    }
                }
            }
            .padding(20)
    }

    private var floatingTransport: some View {
        Transport(model: model)
            .padding(.horizontal, 14).padding(.vertical, 6)
            .frame(maxWidth: 480)
            .background(.ultraThinMaterial, in: Capsule())
            .environment(\.colorScheme, .dark)
    }

    private var gone: NoPicture? {
        if model.mode == .live {
            return model.live.isGone ? NoPicture(since: LatestPictures.shared.time(of: model.camera)) : nil
        }
        return model.gone
    }

    @ViewBuilder private var message: some View {
        if gone != nil {
            EmptyView()
        } else if model.mode == .history, let problem = model.recording.problem {
            Text(problem).modifier(Notice())
        } else if model.mode == .history, case .failed(let problem) = model.history.state {
            Text(problem).modifier(Notice())
        } else if isWaiting {
            ProgressView().tint(.white).controlSize(.large).allowsHitTesting(false)
        }
    }

    /// What to do, or what the camera does.
    @ViewBuilder private var moving: some View {
        if model.mover.isOn, let text = moveStatus {
            Text(text)
                .font(.caption.weight(.semibold)).foregroundStyle(.white)
                .padding(.horizontal, 11).padding(.vertical, 6)
                .background(.ultraThinMaterial, in: Capsule())
                .environment(\.colorScheme, .dark)
                .allowsHitTesting(false)
        }
    }

    private var moveStatus: String? {
        if let problem = model.mover.problem { return problem }
        if model.mover.isTurning || model.mover.isDriving { return "Turning…" }
        if model.mover.isDragOn { return "Drag or tap to turn" }
        return nil
    }

    private var isWaiting: Bool {
        model.mode == .live ? model.live.state == .connecting : !model.recording.isReady
    }

    private var badgeContent: some View {
        HStack(spacing: 5) {
            if model.mode == .live {
                Circle().fill(model.live.state == .playing ? .red : .gray).frame(width: 7, height: 7)
                Text("Live")
            } else {
                Text("\(Format.day(model.at)), \(Format.time(model.at))").monospacedDigit()
            }
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(.white)
        .lineLimit(1)
        .fixedSize()
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
    }

    private var badge: some View {
        badgeContent
            .padding(.horizontal, 9).padding(.vertical, 5)
            .background(.black.opacity(0.5), in: Capsule())
    }

    private var fullScreenBadge: some View {
        badgeContent
            .padding(.horizontal, 11).padding(.vertical, 6)
            .background(.ultraThinMaterial, in: Capsule())
            .environment(\.colorScheme, .dark)
    }

    private var fullScreenOverlay: some View {
        ZStack {
            if showsOverlay {
                VStack(spacing: 0) {
                    LinearGradient(colors: [.black.opacity(0.6), .clear], startPoint: .top, endPoint: .bottom)
                        .frame(height: 120)
                    Spacer(minLength: 0)
                    LinearGradient(colors: [.clear, .black.opacity(0.6)], startPoint: .top, endPoint: .bottom)
                        .frame(height: 120)
                }
                .ignoresSafeArea()
                .allowsHitTesting(false)
                .transition(.opacity)
            }

            VStack(spacing: 0) {
                VStack(spacing: 10) {
                    HStack(spacing: 12) {
                        if showsOverlay {
                            Button { if isFull { withAnimation { isFull = false } } else { dismiss() } } label: {
                                Image(systemName: isFull ? "arrow.down.right.and.arrow.up.left" : "chevron.left")
                                    .modifier(FullScreenButton())
                            }
                            .accessibilityLabel(isFull ? "Leave full screen" : "Back")

                            Text(model.camera.name)
                                .font(.headline)
                                .foregroundStyle(.white)
                                .lineLimit(1)
                                .shadow(color: .black.opacity(0.5), radius: 3, y: 1)
                        }

                        Spacer(minLength: 8)

                        if showsOverlay {
                            fullScreenBadge
                        }

                        if model.camera.canMove, model.mode == .live, showsOverlay || model.mover.isOn {
                            Button { withAnimation { model.mover.toggle() } } label: {
                                Image(systemName: "arrow.up.and.down.and.arrow.left.and.right")
                                    .modifier(FullScreenButton(isOn: model.mover.isOn))
                            }
                            .accessibilityLabel("Move the camera")
                            .accessibilityAddTraits(model.mover.isOn ? .isSelected : [])
                        }
                    }
                    .frame(minHeight: 40)

                    moving
                }
                .transition(.opacity)

                Spacer(minLength: 0)

                VStack(spacing: 10) {
                    if model.mover.isOn, model.mode == .live {
                        MovePad(mover: model.mover, buttonSize: 40)
                            .transition(.opacity)
                    }
                    if showsOverlay {
                        floatingTransport
                            .transition(.opacity)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, heightClass == .compact ? 12 : 8)
            .padding(.bottom, heightClass == .compact ? 8 : 12)
        }
    }

    // MARK: below it

    private var panel: some View {
        VStack(spacing: 0) {
            Transport(model: model).padding(.horizontal, 12).padding(.vertical, 6)
            latest
            Divider()
            if model.history.state == .ready, model.history.clips.isEmpty {
                ContentUnavailableView("Nothing recorded yet", systemImage: "film",
                                       description: Text("What the server records shows up here, a minute at a time."))
            } else {
                header.padding(.horizontal, 12).padding(.vertical, 6)
                Timeline(model: model)
                    .overlay { if model.history.state == .loading { ProgressView() } }
                    .ignoresSafeArea(edges: .bottom)
            }
        }
    }

    /// Who was there last. The timeline below has them all.
    @ViewBuilder private var latest: some View {
        let visits = events.events.lazy.filter { $0.camera == model.camera.id && $0.hasVideo }.prefix(20)
        if !visits.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 10) {
                    ForEach(Array(visits), id: \.key) { event in
                        Button { model.go(to: event) } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                EventPicture(event: event, api: model.api)
                                    .frame(width: 104, height: 58)
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                HStack(spacing: 4) {
                                    Text(event.name).fontWeight(.semibold)
                                    Text(event.isNow() ? "Now" : Format.shortTime(event.start)).foregroundStyle(.secondary)
                                }
                                .font(.caption2.monospacedDigit()).lineLimit(1)
                            }
                            .frame(width: 104, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityElement(children: .ignore)
                        .accessibilityAddTraits(.isButton)
                        .accessibilityLabel("\(event.name), \(Format.day(event.start)), \(Format.shortTime(event.start))")
                    }
                }
                .padding(.horizontal, 12)
            }
            .frame(height: 78)
            .padding(.bottom, 8)
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
        }
    }

    @ViewBuilder private var header: some View {
        if model.selection != nil {
            selectionBar.frame(height: 34)
        } else {
            HStack(spacing: 4) {
                dayButton
                Spacer()
                eventButtons(isWide: false)
            }
            .frame(height: 34)
        }
    }

    @ViewBuilder private var selectionBar: some View {
        if let selection = model.selection {
            HStack {
                Button("Cancel") { model.endSelection() }
                Spacer()
                Text(model.isSelectionRecorded ? Format.length(selection.length) : "Nothing recorded")
                    .font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                Spacer()
                Button("Save") { export = VideoExportRequest(camera: model.camera, span: selection) }
                    .bold()
                    .disabled(!model.isSelectionRecorded)
            }
        }
    }

    private var dayButton: some View {
        Button { showsDays = true } label: {
            HStack(spacing: 4) {
                Text(Format.day(model.at))
                Image(systemName: "chevron.down").font(.caption.bold())
            }
            .font(.subheadline.weight(.semibold))
        }
        .foregroundStyle(.tint)
        .accessibilityHint("Chooses another day")
    }

    /// Older is where the timeline has it: below, or to the left.
    private func eventButtons(isWide: Bool) -> some View {
        HStack(spacing: 4) {
            button(isWide ? "chevron.left" : "chevron.down", "Previous event", isEnabled: model.previousEvent != nil) {
                if let event = model.previousEvent { model.go(to: event) }
            }
            button(isWide ? "chevron.right" : "chevron.up", "Next event", isEnabled: model.nextEvent != nil) {
                if let event = model.nextEvent { model.go(to: event) }
            }
            button("scissors", "Save a clip", isEnabled: !model.history.clips.isEmpty) {
                if isWide { showsTimeline = true }
                model.startSelection()
            }
        }
        .foregroundStyle(.tint)
    }

    private func button(_ symbol: String, _ label: String, isEnabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.subheadline.weight(.semibold)).frame(width: 40, height: 34)
                .contentShape(Rectangle())
        }
        .disabled(!isEnabled)
        .accessibilityLabel(label)
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .principal) {
            if cameras.visible.count > 1 {
                Menu {
                    ForEach(cameras.visible) { camera in
                        // The other camera at the same moment.
                        Button { change(to: camera) } label: {
                            if camera == model.camera { Label(camera.name, systemImage: "checkmark") } else { Text(camera.name) }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(model.camera.name).font(.headline)
                        Image(systemName: "chevron.down").font(.caption2.bold()).foregroundStyle(.secondary)
                    }
                    .foregroundStyle(Color.primary)
                }
                .accessibilityLabel("\(model.camera.name), choose another camera")
            } else {
                Text(model.camera.name).font(.headline)
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button { showsSettings = true } label: { Label("Camera settings", systemImage: "gearshape") }
        }
    }

    private func change(to camera: Camera) {
        guard camera != model.camera else { return }
        onSwitch(CameraDestination(camera: camera, at: model.mode == .live ? nil : model.at))
    }
}

/// Sound, moving, and back to live, with room for more at both sides.
private struct Transport<Leading: View, Trailing: View>: View {
    @Bindable var model: CameraModel
    @ViewBuilder var leading: Leading
    @ViewBuilder var trailing: Trailing
    private var speeds: [Float] { [1, 2, 4, 8] }

    var body: some View {
        let isLive = model.mode == .live
        HStack(spacing: 0) {
            HStack(spacing: 14) {
                Button { model.goLive() } label: {
                    Text("LIVE").font(.caption.bold())
                        .lineLimit(1)
                        .fixedSize()
                        .foregroundStyle(isLive ? Color.white : .secondary)
                        .padding(.horizontal, 9).padding(.vertical, 5)
                        .background(isLive ? AnyShapeStyle(Color.red) : AnyShapeStyle(.quaternary), in: Capsule())
                }
                .accessibilityLabel(isLive ? "Live" : "Go to live")
                leading
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 12) {
                icon("gobackward.10", "Back 10 seconds", isDisabled: model.history.clips.isEmpty) {
                    model.skip(-10 * .second)
                }
                icon(isLive || model.recording.isPlaying ? "pause.fill" : "play.fill",
                     isLive || model.recording.isPlaying ? "Pause" : "Play",
                     font: .title2, isDisabled: isLive) {
                    model.togglePlaying()
                }
                icon("goforward.10", "Forward 10 seconds", isDisabled: isLive) {
                    model.skip(10 * .second)
                }
            }

            HStack(spacing: 4) {
                trailing
                Menu {
                    Picker("Speed", selection: $model.speed) {
                        ForEach(speeds, id: \.self) { Text("\(Int($0))×").tag($0) }
                    }
                } label: {
                    Text("\(Int(model.speed))×")
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .lineLimit(1)
                        .fixedSize()
                        .frame(width: 34, height: 44).contentShape(Rectangle())
                }
                .accessibilityLabel("Speed")
                .disabled(isLive)
                .opacity(isLive ? 0.35 : 1)
                icon(model.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill",
                     model.isMuted ? "Turn sound on" : "Turn sound off", isDisabled: false) {
                    model.isMuted.toggle()
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .foregroundStyle(Color.primary)
    }

    private func icon(_ symbol: String, _ label: String, font: Font = .title3, isDisabled: Bool,
                      action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(font).frame(width: 38, height: 44).contentShape(Rectangle())
        }
        .accessibilityLabel(label)
        .disabled(isDisabled)
        .opacity(isDisabled ? 0.35 : 1)
    }
}

private extension Transport where Leading == EmptyView, Trailing == EmptyView {
    init(model: CameraModel) { self.init(model: model, leading: { EmptyView() }, trailing: { EmptyView() }) }
}

/// Another day, at the same time.
private struct DayPicker: View {
    @Environment(\.dismiss) private var dismiss
    let at: Milliseconds
    let from: Milliseconds
    let to: Milliseconds
    let onChoose: (Milliseconds) -> Void

    var body: some View {
        NavigationStack {
            DatePicker("Day", selection: Binding(get: { at.date }, set: { date in
                onChoose(min(to, date.timeIntervalSince1970 * 1000))
                dismiss()
            }), in: from.date...max(from, to).date, displayedComponents: .date)
                .datePickerStyle(.graphical)
                .padding(.horizontal)
                .navigationTitle("Go to a day")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
        .presentationDetents([.height(460)])
    }
}

private struct OverVideo: ViewModifier {
    var isOn = false

    func body(content: Content) -> some View {
        content.font(.subheadline.weight(.semibold)).foregroundStyle(isOn ? .black : .white)
            .frame(width: 36, height: 36)
            .background(isOn ? .white : .black.opacity(0.5), in: Circle())
    }
}

private struct FullScreenButton: ViewModifier {
    var isOn = false

    func body(content: Content) -> some View {
        content.font(.subheadline.weight(.semibold)).foregroundStyle(isOn ? .black : .white)
            .frame(width: 40, height: 40)
            .background(
                isOn ? AnyShapeStyle(Color.white) : AnyShapeStyle(.ultraThinMaterial),
                in: Circle()
            )
            .environment(\.colorScheme, .dark)
    }
}

private struct Notice: ViewModifier {
    func body(content: Content) -> some View {
        content.font(.footnote.weight(.medium)).foregroundStyle(.white).multilineTextAlignment(.center)
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(.black.opacity(0.65), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .padding()
            .allowsHitTesting(false)
    }
}

/// Floating pan/tilt buttons (left, up, down, right) plus a toggle for drag/tap-to-move on the video.
private struct MovePad: View {
    let mover: CameraMover
    let buttonSize: CGFloat

    @State private var feedbackCount = 0

    var body: some View {
        HStack(spacing: 4) {
            DirectionButton(symbol: "chevron.left", label: "Turn left", size: buttonSize) {
                start(right: -CameraMover.driveSpeed, down: 0)
            } onStop: {
                mover.stopDrive()
            }
            DirectionButton(symbol: "chevron.up", label: "Turn up", size: buttonSize) {
                start(right: 0, down: -CameraMover.driveSpeed)
            } onStop: {
                mover.stopDrive()
            }
            DirectionButton(symbol: "chevron.down", label: "Turn down", size: buttonSize) {
                start(right: 0, down: CameraMover.driveSpeed)
            } onStop: {
                mover.stopDrive()
            }
            DirectionButton(symbol: "chevron.right", label: "Turn right", size: buttonSize) {
                start(right: CameraMover.driveSpeed, down: 0)
            } onStop: {
                mover.stopDrive()
            }

            Rectangle()
                .fill(.white.opacity(0.2))
                .frame(width: 1, height: buttonSize * 0.55)
                .padding(.horizontal, 2)

            Button { withAnimation { mover.toggleDrag() } } label: {
                Image(systemName: "viewfinder")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(mover.isDragOn ? Color.onBeacon : .white)
                    .frame(width: buttonSize, height: buttonSize)
                    .background(
                        mover.isDragOn ? Color.beacon : Color.white.opacity(0.12),
                        in: Circle()
                    )
            }
            .accessibilityLabel(mover.isDragOn ? "Disable drag or tap to turn" : "Drag or tap to turn")
            .accessibilityAddTraits(mover.isDragOn ? .isSelected : [])
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 5)
        .background(.ultraThinMaterial, in: Capsule())
        .environment(\.colorScheme, .dark)
        .sensoryFeedback(.impact(flexibility: .soft, intensity: 0.5), trigger: feedbackCount)
    }

    private func start(right: CGFloat, down: CGFloat) {
        feedbackCount += 1
        mover.startDrive(right: right, down: down)
    }
}

private struct DirectionButton: View {
    let symbol: String
    let label: String
    let size: CGFloat
    let onStart: () -> Void
    let onStop: () -> Void

    @State private var isPressed = false

    var body: some View {
        Image(systemName: symbol)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(isPressed ? Color.white.opacity(0.26) : Color.white.opacity(0.12), in: Circle())
            .scaleEffect(isPressed ? 0.92 : 1)
            .animation(.easeOut(duration: 0.1), value: isPressed)
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let inside = value.location.x >= -8 && value.location.x <= size + 8
                            && value.location.y >= -8 && value.location.y <= size + 8
                        if !isPressed, inside {
                            isPressed = true
                            onStart()
                        } else if !inside, isPressed {
                            stop()
                        }
                    }
                    .onEnded { _ in stop() }
            )
            .onDisappear { stop() }
            .accessibilityElement()
            .accessibilityLabel(label)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction {
                onStart()
                Task {
                    try? await Task.sleep(for: .milliseconds(120))
                    onStop()
                }
            }
    }

    private func stop() {
        guard isPressed else { return }
        isPressed = false
        onStop()
    }
}
