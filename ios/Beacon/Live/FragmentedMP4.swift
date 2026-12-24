import CoreMedia

/// Takes an endless MP4 apart as it arrives: a header (`moov`), and then pairs of a box that says where the
/// frames are (`moof`) and one that has them (`mdat`). iOS has nothing that plays those from a connection.
struct FragmentedMP4 {
    enum Problem: Error { case invalid, tooLarge }

    struct Frames {
        let isVideo: Bool
        let buffers: [CMSampleBuffer]
    }

    /// No box can be larger, whatever arrives.
    private static let largestBox = 16 << 20

    private struct Track {
        let isVideo: Bool
        let timescale: Int32
        let format: CMFormatDescription
    }

    private var pending = Data()
    private var tracks: [UInt32: Track] = [:]
    private var defaults: [UInt32: (duration: UInt32, size: UInt32, flags: UInt32)] = [:]
    private var moof: Data?

    var hasSound: Bool { tracks.values.contains { !$0.isVideo } }

    /// Returns the frames that are complete now.
    mutating func append(_ data: Data) throws -> [Frames] {
        pending.append(data)
        var frames: [Frames] = []
        while pending.count >= 8 {
            let start = pending.startIndex
            let size = Int(Reader(pending).peek32())
            guard size >= 8 else { throw Problem.invalid }
            guard size <= Self.largestBox else { throw Problem.tooLarge }
            guard pending.count >= size else { break }
            let box = pending.subdata(in: start..<start + size)
            pending.removeSubrange(start..<start + size)
            switch String(decoding: box[4..<8], as: UTF8.self) {
            case "moov": try readHeader(box)
            case "moof": moof = box
            case "mdat":
                if let moof { frames += try readFrames(moof, box) }
                moof = nil
            default: break
            }
        }
        return frames
    }

    // MARK: the header

    private mutating func readHeader(_ moov: Data) throws {
        tracks = [:]
        for trak in try Box.children(of: moov, from: 8) where trak.type == "trak" {
            guard let header = try trak.find("tkhd"), let mdhd = try trak.find("mdia", "mdhd"),
                  let stsd = try trak.find("mdia", "minf", "stbl", "stsd") else { throw Problem.invalid }
            var reader = Reader(header.body)
            let isLong = try reader.u32() >> 24 == 1
            try reader.skip(isLong ? 16 : 8)
            let id = try reader.u32()

            reader = Reader(mdhd.body)
            let isLongMedia = try reader.u32() >> 24 == 1
            try reader.skip(isLongMedia ? 16 : 8)
            let timescale = try reader.u32()
            guard timescale > 0, timescale <= Int32.max else { throw Problem.invalid }

            guard let entry = try Box.children(of: stsd.body, from: 8).first else { throw Problem.invalid }
            let isVideo = ["avc1", "avc3", "hvc1", "hev1"].contains(entry.type)
            guard let format = isVideo ? try videoFormat(entry) : entry.type == "mp4a" ? try soundFormat(entry) : nil
            else { continue }
            tracks[id] = Track(isVideo: isVideo, timescale: Int32(timescale), format: format)
        }
        for trex in try Box.children(of: moov, from: 8).first(where: { $0.type == "mvex" })?.children(from: 0) ?? []
        where trex.type == "trex" {
            var reader = Reader(trex.body)
            try reader.skip(4)
            let id = try reader.u32()
            try reader.skip(4)
            defaults[id] = (try reader.u32(), try reader.u32(), try reader.u32())
        }
    }

    private func videoFormat(_ entry: Box) throws -> CMFormatDescription? {
        var reader = Reader(entry.body)
        try reader.skip(24)
        let (width, height) = (try reader.u16(), try reader.u16())
        guard let config = try entry.children(from: 78).first(where: { ["avcC", "hvcC"].contains($0.type) })
        else { throw Problem.invalid }
        var format: CMFormatDescription?
        CMVideoFormatDescriptionCreate(
            allocator: nil, codecType: config.type == "avcC" ? kCMVideoCodecType_H264 : kCMVideoCodecType_HEVC,
            width: Int32(width), height: Int32(height),
            extensions: [
                kCMFormatDescriptionExtension_SampleDescriptionExtensionAtoms: [config.type: config.body] as CFDictionary,
            ] as CFDictionary,
            formatDescriptionOut: &format)
        return format
    }

    private func soundFormat(_ entry: Box) throws -> CMFormatDescription? {
        var reader = Reader(entry.body)
        try reader.skip(16)
        let channels = try reader.u16()
        try reader.skip(6)
        let rate = try reader.u32() >> 16
        guard let esds = try entry.children(from: 28).first(where: { $0.type == "esds" }), esds.body.count > 4
        else { throw Problem.invalid }
        var sound = AudioStreamBasicDescription(
            mSampleRate: Float64(rate), mFormatID: kAudioFormatMPEG4AAC, mFormatFlags: 0, mBytesPerPacket: 0,
            mFramesPerPacket: 1024, mBytesPerFrame: 0, mChannelsPerFrame: UInt32(channels), mBitsPerChannel: 0,
            mReserved: 0)
        let cookie = [UInt8](esds.body.dropFirst(4))
        var format: CMFormatDescription?
        CMAudioFormatDescriptionCreate(
            allocator: nil, asbd: &sound, layoutSize: 0, layout: nil, magicCookieSize: cookie.count,
            magicCookie: cookie, extensions: nil, formatDescriptionOut: &format)
        return format
    }

    // MARK: the frames

    private func readFrames(_ moof: Data, _ mdat: Data) throws -> [Frames] {
        var found: [Frames] = []
        for traf in try Box.children(of: moof, from: 8) where traf.type == "traf" {
            let boxes = try traf.children(from: 0)
            guard let tfhd = boxes.first(where: { $0.type == "tfhd" }) else { throw Problem.invalid }
            var reader = Reader(tfhd.body)
            let has = try reader.u32() & 0xFFFFFF
            let id = try reader.u32()
            guard let track = tracks[id] else { continue }
            // Where the frames are counts from the `moof`, not from the start of a file.
            guard has & 0x1 == 0 else { throw Problem.invalid }
            var (duration, size, flags) = defaults[id] ?? (0, 0, 0)
            if has & 0x2 != 0 { try reader.skip(4) }
            if has & 0x8 != 0 { duration = try reader.u32() }
            if has & 0x10 != 0 { size = try reader.u32() }
            if has & 0x20 != 0 { flags = try reader.u32() }

            var time: Int64 = 0
            if let tfdt = boxes.first(where: { $0.type == "tfdt" }) {
                var reader = Reader(tfdt.body)
                time = try reader.u32() >> 24 == 1 ? Int64(bitPattern: reader.u64()) : Int64(reader.u32())
            }

            var buffers: [CMSampleBuffer] = []
            var position = 8
            for trun in boxes where trun.type == "trun" {
                var reader = Reader(trun.body)
                let has = try reader.u32() & 0xFFFFFF
                let count = try reader.u32()
                if has & 0x1 != 0 { position = Int(Int32(bitPattern: try reader.u32())) - moof.count }
                var first = has & 0x4 != 0 ? try reader.u32() : nil
                for _ in 0..<count {
                    let sampleDuration = has & 0x100 != 0 ? try reader.u32() : duration
                    let sampleSize = Int(has & 0x200 != 0 ? try reader.u32() : size)
                    let ownFlags = has & 0x400 != 0 ? try reader.u32() : flags
                    let offset = has & 0x800 != 0 ? Int64(Int32(bitPattern: try reader.u32())) : 0
                    guard position >= 8, sampleSize > 0, position + sampleSize <= mdat.count
                    else { throw Problem.invalid }
                    let isKey = (first ?? ownFlags) & 0x10000 == 0
                    first = nil
                    buffers.append(try sample(
                        mdat[position..<position + sampleSize], track: track, time: time, offset: offset,
                        duration: sampleDuration, isKey: isKey))
                    position += sampleSize
                    time += Int64(sampleDuration)
                }
            }
            found.append(Frames(isVideo: track.isVideo, buffers: buffers))
        }
        return found
    }

    private func sample(_ data: Data, track: Track, time: Int64, offset: Int64, duration: UInt32,
                        isKey: Bool) throws -> CMSampleBuffer {
        var block: CMBlockBuffer?
        CMBlockBufferCreateWithMemoryBlock(
            allocator: nil, memoryBlock: nil, blockLength: data.count, blockAllocator: nil, customBlockSource: nil,
            offsetToData: 0, dataLength: data.count, flags: kCMBlockBufferAssureMemoryNowFlag, blockBufferOut: &block)
        guard let block, data.withUnsafeBytes({
            CMBlockBufferReplaceDataBytes(with: $0.baseAddress!, blockBuffer: block, offsetIntoDestination: 0,
                                          dataLength: data.count)
        }) == noErr else { throw Problem.invalid }

        var timing = CMSampleTimingInfo(
            duration: CMTime(value: Int64(duration), timescale: track.timescale),
            presentationTimeStamp: CMTime(value: time + offset, timescale: track.timescale),
            decodeTimeStamp: CMTime(value: time, timescale: track.timescale))
        var size = data.count
        var sample: CMSampleBuffer?
        CMSampleBufferCreateReady(
            allocator: nil, dataBuffer: block, formatDescription: track.format, sampleCount: 1,
            sampleTimingEntryCount: 1, sampleTimingArray: &timing, sampleSizeEntryCount: 1, sampleSizeArray: &size,
            sampleBufferOut: &sample)
        guard let sample else { throw Problem.invalid }
        if track.isVideo { sample.sampleAttachments[0][.notSync] = !isKey }
        return sample
    }
}

/// A part of an MP4: a size, a name of four letters, and what is in it.
private struct Box {
    let type: String
    let body: Data

    func children(from offset: Int) throws -> [Box] { try Box.children(of: body, from: offset) }

    /// The box at a path below this one.
    func find(_ path: String...) throws -> Box? {
        var box: Box? = self
        for type in path { box = try box?.children(from: 0).first { $0.type == type } }
        return box
    }

    static func children(of data: Data, from offset: Int) throws -> [Box] {
        var reader = Reader(data)
        try reader.skip(offset)
        var boxes: [Box] = []
        while reader.left >= 8 {
            let size = Int(try reader.u32())
            let type = String(decoding: try reader.bytes(4), as: UTF8.self)
            guard size >= 8 else { throw FragmentedMP4.Problem.invalid }
            boxes.append(Box(type: type, body: try reader.bytes(size - 8)))
        }
        return boxes
    }
}

/// Reads numbers, the largest byte first, and fails at the end.
private struct Reader {
    private var data: Data
    init(_ data: Data) { self.data = data }

    var left: Int { data.count }

    func peek32() -> UInt32 { data.prefix(4).reduce(0) { $0 << 8 | UInt32($1) } }

    mutating func skip(_ count: Int) throws { _ = try bytes(count) }

    mutating func bytes(_ count: Int) throws -> Data {
        guard count >= 0, count <= data.count else { throw FragmentedMP4.Problem.invalid }
        defer { data = data.dropFirst(count) }
        return data.prefix(count)
    }

    mutating func u16() throws -> UInt16 { UInt16(truncatingIfNeeded: try number(2)) }
    mutating func u32() throws -> UInt32 { UInt32(truncatingIfNeeded: try number(4)) }
    mutating func u64() throws -> UInt64 { try number(8) }

    private mutating func number(_ count: Int) throws -> UInt64 {
        try bytes(count).reduce(0) { $0 << 8 | UInt64($1) }
    }
}
