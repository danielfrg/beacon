# Agent instructions

Beacon is a NVR server and app written in Blood.
Plus a client iOS app.

It uses the Blood programming language, if you dont have it you can set it up
by following these instructions: https://github.com/anomalyco/blood and read its skill.

Designed to replace Frigate which souce can be found in `~/code/frigate`.

## Server structure

A Laravel-like structure in `server/`:

- `main.blood`: starts the app, nothing else
- `bootstrap/`: puts settings, services and routes together
- `routes/`: every URL, in one place
- `handlers/`: one per resource: reads the request, returns the response
- `services/`: what handlers use, swappable in tests
- `workers/`: what runs in the background, next to the server
- `internal/`: code that knows nothing about HTTP
- `tests/`: tests that go through the routes

There are two sets of routes over the same services:

- `routes/web.blood`: pages for the browser, rendered with Inertia (`internal/inertia/`). A handler
  names a Svelte component in `web/src/pages/` and gives it props.
- `routes/api.blood`: the JSON API, for iOS and other clients. The web client only takes
  the cameras' pictures, live video and recordings from it.
- `routes/streams.blood`: the API routes that stream, live video and downloads, because `http.Api` can't.

Nothing is in a database: recordings, and next to them when something moved and the events, are files in
a folder for each camera, see `internal/recordings/`. An event is saved again as it goes on, and its last
line counts. What can be turned off in the web client is in `services/switches.blood`, only in memory.

What Beacon has to say goes to `services/logs.blood`, which prints it and keeps it for the settings page.
Never put a camera's address in it, or anything else that can have a password.

The first camera is the main one, that clients show large: `main = true` in `beacon.toml` puts one there.
A camera that sends nothing keeps its last picture in `services/pictures.blood`, with the time it is from.

Cameras with `onvif` in `beacon.toml` can be turned: clients ask in parts of the picture, moves wait in
`services/moves.blood`, and `workers/moves.blood` sends them to the camera with `internal/onvif/`. Cameras don't
say when they are there and their video comes seconds later, so both are estimates. Meanwhile motion isn't looked for.

## Detector

`detector/` is a Blood package and a program of its own: pictures go in through stdin, and a line of JSON
comes out for each. It runs `.tflite` models with TensorFlow Lite, a C library that
`detector/build-tflite.sh` builds into `detector/lib/`. No links to models in the code: they are settings.

- `tflite/`: the C functions, and a model that uses them
- `ssd.blood`: reads the answers of one family of models
- `tflite/coral.c`: finds the Coral's driver when the detector starts, so that it isn't needed to build

The server runs it from `workers/detection.blood`, with `internal/detection/`. The motion workers leave
pictures of what moves in `services/crops.blood` and never wait for it, so it can be slow or hang.

## Container

The `Dockerfile` builds everything on Linux, and its `test` stage runs the tests there.
`.github/workflows/image.yml` does both, checks the image with `scripts/container-smoke.sh` and publishes
it from `main`.

## Resources

One of the goals is to keep low memory and CPU usage. Everything kept in memory has a limit, no matter how long Beacon runs, how
many people watch or what a camera sends. Measure `ffmpeg` too: it uses more than Beacon.

## Web client structure

Svelte 5, Inertia and TypeScript. In `web/src/`:

- `pages/`: one component per page, named by the handlers (`Cameras/Index`)
- `components/`: what pages share
- `lib/`: helpers, and `types.ts`, which mirrors the Blood structs the pages are given

A camera has one page, live and for its recordings. Its timeline is `Across.svelte`, and `Timeline.svelte` on phones.
Keys do the same on every page: a page gives `Layout.svelte` its `actions`, and `lib/keys.ts` has the list of them,
which the settings show. "Go to…" is `Palette.svelte`, and `lib/goto.ts` finds what was typed.
Where there is no picture, the last one is shown in black and white with its time, never an empty box.

It has its own look: `@ui-sdk/svelte` for behavior and our own CSS, without the shared design system.
The colors are in `app.css`, each with a value for light and for dark: use those, and look at both. Read `web/node_modules/@ui-sdk/svelte/docs/llms.txt` before using ui-sdk.

## iOS app structure

SwiftUI, for iPhone and iPad, without packages. In `ios/`: `project.yml` makes the Xcode project with
XcodeGen, so never edit that. In `ios/Beacon/`:

- `API/`: what the server answers, a mirror of `routes/api.blood` and `routes/streams.blood`
- `Cameras/`: the list, and on an iPad `WallLayout`: the main camera large, the others below and the latest events.
  `Camera/`: one camera, with `CameraModel` for being live or at a moment of its recordings
  and `CameraMover` for turning it
- `Timeline/`: `TimelineLayout` has the math, `TimelineScroller` the gestures. `TimelineAcross` is for an iPad on its side,
  where it and the events open and close
- `Live/`: takes the endless MP4 apart, because iOS can't play one from a connection
- `Recordings/`: plays clip after clip. `AVPlayer` doesn't take the short answers of the recordings route,
  so `RecordingLoader` gets them
- `Events/`, `Settings/`

It should feel like a native iOS app: system navigation, SF Symbols and standard gestures. Dark first, and
the video is what counts. Be careful with battery and data: only the camera on the screen has live video.
The signing team and bundle id are only in `ios/Config/Local.xcconfig`, which git ignores.

After edits run `just ios-test`. `BeaconUITests` uses the app with a real server, see its first lines.

## Blood

- It is pre-alpha: don't guess syntax or library APIs. Run `blood guide`, `blood guide std`,
  `blood guide list` or `blood show NAME`.
- After edits run `just test`, and `just check` before finishing. Run Blood commands one at a time. Lint advice about `http.*` and `tls.*` is about Blood's own packages.
- Keep the package in `server/`: Blood refuses symlinks, so it can't share a folder with
  `node_modules`.

Never include real hostnames, domains or IPs in the repo; use example.com and
RFC 5737 addresses in docs and tests.
