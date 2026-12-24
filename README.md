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
