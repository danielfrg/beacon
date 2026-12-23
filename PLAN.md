# Plan

## Goal

```
cameras ── RTSP ── Beacon server (Blood) ── HTTP API and video ─┬─ web client
                                                                ├─ iOS client
                                                                └─ desktop client?
```

Beacon replaces Frigate completely: it connects to the cameras, shows them live, records, and
detects objects. Clients only know Beacon's API, which is defined once in `server/routes/`.

## Steps

1. [x] Blood installed, a program that runs.
2. [x] A web server that says hello.
3. [x] A Laravel-like structure, with a health check and a made-up camera list.
4. [ ] The client-server architecture, for the web: real cameras from a configuration file, and a web
   client that lists them.

After that, in an order still to be decided: snapshots, live video, recording, object detection,
deployment, the iOS client.

## Open questions

Blood has no packages for RTSP, H.264/H.265, MP4 or WebRTC, and none for running detection models.

- **Video:** write the parts we need in Blood, or run `ffmpeg` next to Beacon as Frigate does?
- **Live view:** WebRTC is a lot to write. Fragmented MP4 over HTTP is simpler, with more delay.
- **Detection:** what runs the model, and on which hardware?
