# Beacon

A fast and lightweight NVR server written in [Blood](https://blood-lang.org/).
Plus an universal iOS app.

## Usage

Create a `beacon.toml` file (see the example one), optionally a `.env` one
for your camera passwords and use the pre-built image:

```sh
docker run -it -p 8080:8080 \
    --env-file .env \
    -v ./beacon.toml:/config/beacon.toml:ro \
    -v beacon-data:/data \
    ghcr.io/danielfrg/beacon:latest
```

Beacon has no auth: only let computers you trust reach it.

Recordings and models are lost with the container unless both `dir` settings are in a volume, like
`/data/recordings` and `/data/models`.

For a Coral on USB, set `device = "coral"` and a model made for it, and add
`--user root --privileged -v /dev/bus/usb:/dev/bus/usb`. Only one program can use it at a time.

## Development

Dependencies are: [Blood](https://blood-lang.org/), ffmpeg, Node, pnpm, just and watchexec.

Copy `beacon.example.toml` to `beacon.toml`, add your cameras, and:

```sh
just install  # fetch Blood deps and install web deps
just dev
```

The detection requires a build step so it requires git, cmake and a C++ compiler.
Run `just detector` and add a `[detector]` section in the beacon.toml

## iOS app

Waiting for AppStore approval, for now tell your agent to build it and deploy it to your devices.

