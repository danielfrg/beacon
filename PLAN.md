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
    - [x] The Coral: about 11 ms for a picture, with one on USB.
    - [x] What was found on the timeline.
    - [ ] YOLO models.
11. [x] Events: following a person or animal from picture to picture, and keeping each visit once, with
    when it started and ended, and its best picture.
12. [x] Events in the web client: on the timeline, and as a list for all cameras.
13. [x] Keeping the video of events for longer than the rest: 30 days by default, but in at most half of
    the space, so that there is always room for what is recorded now.
14. [x] Downloading the video between two times, or of an event, as one MP4.
15. [x] The cameras in Home Assistant, without MQTT. See below.
16. [x] Settings in the web client: what Beacon uses, its log and its configuration. Cameras, recording, sound
    and detection can be turned off there until Beacon starts again. The rest is only in `beacon.toml`.

After that: notifications in the iOS app, which has live video, history, events and clips.

The container image has only what runs: Beacon, the web client, the detector with its library, `ffmpeg`
and the Coral's driver. The model isn't in it. GitHub builds it, and publishes it from `main`.

## Home Assistant

Only to see the cameras there. That needs no MQTT and nothing new in Beacon: Home Assistant's own Generic
Camera integration takes two addresses for each camera.

- Still image: `https://beacon.example.com/api/cameras/front_door/picture`
- Stream source: `https://beacon.example.com/api/cameras/front_door/live`

Sensors for what is seen, and notifications, would need an integration of our own. Not planned.

## What Frigate has and Beacon doesn't

Besides steps 11 to 15. In each group, the more useful ones first.

Useful for most homes:

- **Notifications** without Home Assistant, in the browser.
- **Reviewing:** events marked as seen, and the important ones apart from the others.
- **Zones:** parts of the picture with a name, to only care about a person at the door. Beacon can only
  ignore motion in a part.
- **Filters for what is found:** how sure the model has to be, and how big a thing is, for each camera.
- **Things that stay,** like a parked car, which shouldn't be a new event each time.
- **Decoding video on the graphics chip,** for less CPU use.
- **Saved views** for cameras that turn, and going back to the main one by themselves. Dragging the live
  video turns them already (ONVIF).
- **Login,** and users who only see some cameras. Without it, whoever reaches Beacon sees everything.
- **Health:** metrics for Prometheus, and what was used over time.

Nice to have:

- Changing all settings in the web client, for good.
- Small previews while moving along the timeline, and time-lapses.
- Searching the recordings for motion in one part of the picture.
- WebRTC, with less delay and talking through the camera.
- Passing cameras on over RTSP, so that they have only one connection.
- Sound other than AAC, and recognizing sounds, like a bark or an alarm.
- More detectors and models: YOLO, and graphics chips.
- All cameras in one video (birdseye).

Probably not for Beacon:

- Faces, license plates, kinds of birds, and models trained at home.
- Searching with words, and descriptions written by an AI model.
- Cameras that follow what moves by themselves.

## Open questions

Beacon runs `ffmpeg` for video. Blood has no package for WebRTC.

- **Live view:** is about a second of delay good enough, or do we need WebRTC?
