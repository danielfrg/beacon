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
