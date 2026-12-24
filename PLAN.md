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
6. [x] Live video, as fragmented MP4 over HTTP, with sound.
7. [x] Recording, all the time, with limits on age and size.
8. [x] Watching the recordings: a history page for each camera, with a timeline.

9. [x] Motion, without a model: found in the camera's small stream, kept next to the recordings and
   shown on the timeline, with bars for how much moved.
10. [ ] The model, in a small program of its own, so that recording goes on when it hangs. By default
    the one Frigate uses, SSDLite MobileDet: the CPU version while developing, the Coral version later.
    - [x] The detector: says what is in a photo. For SSD models that TensorFlow Lite can run.
    - [x] Connected to the cameras: color pictures of what moved go in, and what is found is kept. The
      model is a link or a file in `beacon.toml`, and is downloaded once.
    - [ ] What was found on the timeline.
    - [ ] YOLO models.
11. [ ] Following objects from frame to frame, and keeping each as an event with a picture.
12. [ ] Events in the web client: on the timeline, and as a list.

After that, in an order still to be decided: deployment, the iOS client.

The container is built in two stages: one compiles TensorFlow Lite, with `detector/build-tflite.sh`, and
Beacon. The other has only what runs: Beacon, the detector with its library, `ffmpeg` and the Coral's
driver. The model isn't in it.

## Open questions

Beacon runs `ffmpeg` for video. Blood has no package for WebRTC.

- **Live view:** is about a second of delay good enough, or do we need WebRTC?
- **Detection:** does the detector work with the Coral?
