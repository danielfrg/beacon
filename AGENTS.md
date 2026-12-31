# Agent instructions

Beacon is a lightweight NVR server and web app written in Blood, plus a companion iOS app.

It uses the Blood programming language. If you don't have it, you can set it up
by following these instructions: https://github.com/anomalyco/blood and read its skill.

## Development

Dependencies are: [Blood](https://blood-lang.org/), ffmpeg, Node, pnpm, just and watchexec.

Copy `beacon.example.toml` to `beacon.toml`, add your cameras, and:

```sh
just install  # Install server and web deps
just dev
```

For object detection, run `just detector` (requires git, cmake and a C++ compiler) and add a `[detector]` section to `beacon.toml`.

## Vial framework

Vial provides reusable HTTP, Inertia, static-asset, auth, MCP and SQLite infrastructure shared across Blood apps:
https://github.com/danielfrg/vial

- By default `server/package.blood` points to Vial's GitHub `main` branch (`Dockerfile` and CI always fetch from GitHub via `blood pkg fetch`).
- For local framework development, edit the sibling checkout at `../vial`, commit there, and run `just vial-local` to lock against `../vial`.
- Before committing or pushing `beacon`, push `../vial` and run `just vial-remote` so `server/package.blood` and `server/package.lock` point back to GitHub `main` — never commit a `file://` URL.
- Run `just vial-update` to pull newer commits from Vial's `main` branch.

## Server structure

A Laravel-like structure in `server/`:

- `main.blood`: starts the app, nothing else
- `bootstrap/`: puts settings, services and routes together (`vial.web.ServerOptions` / `vial.web.server_config`, `vial.web.load_frontend`)
- `routes/`: every URL, in one place
- `handlers/`: one per resource: reads the request, returns the response (`handlers/page.blood` holds Beacon's `vial.web.DocumentOptions`)
- `services/`: what handlers use, swappable in tests
- `workers/`: what runs in the background, next to the server
- `internal/`: app-specific domain code that knows nothing about HTTP
- `tests/`: tests that go through the routes

There are two sets of routes over the same services:

- `routes/web.blood`: pages for the browser rendered with Inertia (`vial.web.inertia_render`), static assets (`vial.web.serve_asset` + `vial.web.WebFiles`), and `/healthz`. A handler names a Svelte component in `web/src/pages/` and gives it props.
- `routes/api.blood`: the JSON API under `/api`, for iOS and other clients. The web client only takes cameras' pictures, live video and recordings from it.
- `routes/streams.blood`: streaming API routes (live video and downloads), because `http.Api` can't stream.

Rules and design:

- Nothing is in a database: recordings, motion, and events are files in a folder per camera (`internal/recordings/`). An event is saved again as it goes on, and its last line counts. Runtime switches live in memory in `services/switches.blood`.
- What Beacon has to say goes to `vial.web.Logs`, which prints it and keeps it for the settings page. Never put a camera's address in it, or anything else that can have a password.
- The first camera is the main one shown large (`main = true` in `beacon.toml` puts one there). A camera that sends nothing keeps its last picture in `services/pictures.blood`, with its timestamp.
- Cameras with `onvif` in `beacon.toml` can be turned: clients ask in parts of the picture, moves wait in `services/moves.blood`, and `workers/moves.blood` sends them via `internal/onvif/`. Arrival and video lag are estimates; motion detection pauses while moving.

## Detector

`detector/` is a Blood package and a program of its own: pictures go in through stdin, and a line of JSON comes out for each. It runs `.tflite` models with TensorFlow Lite, built into `detector/lib/` by `detector/build-tflite.sh`. No links to models in the code: they are settings.

- `tflite/`: the C functions, and a model that uses them
- `ssd.blood`: reads the answers of one family of models
- `tflite/coral.c`: finds the Coral's driver at runtime, so it isn't needed to build

The server runs it from `workers/detection.blood` with `internal/detection/`. Motion workers leave crops in `services/crops.blood` and never wait for the detector, so it can be slow or hang without affecting recording.

## Container

The `Dockerfile` builds everything on Linux, and its `test` stage runs the tests there.
`.github/workflows/image.yml` does both, checks the image with `scripts/container-smoke.sh` and publishes
it from `main`.

## Resources

Keep memory and CPU usage low. Everything kept in memory has a limit, no matter how long Beacon runs, how
many people watch or what a camera sends. Measure `ffmpeg` too: it uses more than Beacon.

## Web client structure

Svelte 5, Inertia and TypeScript. In `web/src/`:

- `pages/`: one component per page, named by the handlers (`Cameras/Index`)
- `components/`: what pages share
- `lib/`: helpers, and `types.ts`, which mirrors the Blood structs the pages are given

A camera has one page for live video and recordings. Its timeline is `Across.svelte`, and `Timeline.svelte` on phones.
Keys do the same on every page: a page gives `Layout.svelte` its `actions`, and `lib/keys.ts` lists them for the settings page. "Go to…" is `Palette.svelte` with `lib/goto.ts`.
Where there is no picture, the last one is shown in black and white with its time, never an empty box.

It has its own look: `@ui-sdk/svelte` for behavior with its own CSS in `app.css` — it does not sync `../design-system`.
The colors are in `app.css`, each with a value for light and for dark: use those, and look at both. Read `web/node_modules/@ui-sdk/svelte/docs/llms.txt` before using ui-sdk.

## iOS app structure

SwiftUI, for iPhone and iPad, without packages. In `ios/`: `project.yml` generates the Xcode project with
XcodeGen, so never edit the `.xcodeproj` directly. In `ios/Beacon/`:

- `API/`: what the server answers, mirroring `routes/api.blood` and `routes/streams.blood`
- `Cameras/`: the list, and on iPad `WallLayout` (main camera large, others below, latest events).
  `Camera/`: one camera, with `CameraModel` (live or recordings) and `CameraMover` (ONVIF turns)
- `Timeline/`: `TimelineLayout` has the math, `TimelineScroller` the gestures, `TimelineAcross` for landscape iPad
- `Live/`: takes the endless MP4 apart, because iOS can't play one from a connection
- `Recordings/`: plays clip after clip via `RecordingLoader`, since `AVPlayer` doesn't accept short range answers
- `Events/`, `Settings/`

It should feel like a native iOS app: system navigation, SF Symbols and standard gestures. Dark first, and
video comes first. Be careful with battery and data: only the camera on screen has live video.
The signing team and bundle id live only in `ios/Config/Local.xcconfig`, which git ignores.

After edits run `just ios-test`. `BeaconUITests` uses the app with a real server; see its first lines.

## Blood

- It is pre-alpha: don't guess syntax or library APIs. Run `blood guide`, `blood guide std`,
  `blood guide list` or `blood show NAME`. Lookups only work while the package compiles.
- After edits run `just test`, and `just check` before finishing. Run Blood commands one at a time.
- Keep the package in `server/`: Blood refuses symlinks, so it can't share a folder with
  `node_modules`.

Never include real hostnames, domains or IPs in the repo; use example.com and
RFC 5737 addresses in docs and tests.
