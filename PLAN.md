# Plan

## Goal

```
cameras ── RTSP ── Beacon server (Blood) ── HTTP API and video ─┬─ web client
                                                                ├─ iOS client
                                                                └─ desktop client?
```

Beacon replaces Frigate completely: it connects to the cameras, shows them live, records, and
detects objects. The web client gets its pages from
the server with Inertia; the others use the JSON API. Both are defined in `server/routes/`.

## Steps

1. [x] Blood installed, a program that runs.
2. [x] A web server that says hello.
3. [x] A Laravel-like structure, with a health check and a made-up camera list.
4. [x] A web client for the made-up cameras: Svelte pages rendered with Inertia, next to the JSON API
   for other clients.
5. [x] Real cameras, from a configuration file, with a picture about every second.
6. [x] Live video, as fragmented MP4 over HTTP, without sound for now.
7. [x] Recording, all the time, with limits on age and size.
8. [x] Watching the recordings: a history page for each camera, with a timeline.

After that, in an order still to be decided: object detection, deployment, the iOS client.

## Open questions

Beacon runs `ffmpeg` for video. Blood has no packages for WebRTC, nor for running detection models.

- **Live view:** is about a second of delay good enough, or do we need WebRTC?
- **Detection:** what runs the model, and on which hardware?
