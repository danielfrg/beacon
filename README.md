# Beacon

Beacon is a NVR server and app written in Blood.

## Run the server

Install Blood, ffmpeg, Node, pnpm and watchexec, copy `beacon.example.toml` to `beacon.toml`, add your
cameras, and:

```sh
just install  # once
just dev
```

To find out what moves, turn on `[detector]` in `beacon.toml`. It needs git, cmake, a C++ compiler and
curl, and a program that is built once:

```sh
just detector
```

## iOS app

It shows live video, the history on a timeline, events, and saves clips. It needs iOS 18, Xcode and XcodeGen.
For the simulator:

```sh
just ios
```

For an iPhone, turn on Developer Mode on it and put your team and a bundle id of your own in
`ios/Config/Local.xcconfig`, which git ignores:

```
DEVELOPMENT_TEAM = YOURTEAMID
PRODUCT_BUNDLE_IDENTIFIER = com.example.YourBeacon
```

`just ios-install <UDID>` builds and installs it; `xcrun devicectl list devices` has the UDID. Then enter the
address of your server in the app's settings. iOS only allows plain HTTP to IP addresses and `.local` names:
anything else needs HTTPS. See [ios/RELEASING.md](ios/RELEASING.md) for TestFlight.

## Run it in a container

The configuration file goes in `/config/beacon.toml`. Values in `.env` can't have quotes around them: Docker
makes them part of the value. Beacon has no login: only let computers you trust reach it.

```sh
docker build -t beacon .
docker run -p 127.0.0.1:8080:8080 --env-file .env \
    -v ./beacon.toml:/config/beacon.toml:ro -v beacon-data:/data beacon
```

Recordings and models are lost with the container unless both `dir` settings are in a volume, like
`/data/recordings` and `/data/models`. The user in the container, 1000, has to be able to write there.

For a Coral on USB, set `device = "coral"` and a model made for it, and add
`--user root --privileged -v /dev/bus/usb:/dev/bus/usb`. Only one program can use it at a time.
