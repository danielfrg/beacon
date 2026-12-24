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
11. [ ] Events: following a person or animal from picture to picture, and keeping each visit once, with
    when it started and ended, and its best picture.
12. [ ] Events in the web client: on the timeline, and as a list for all cameras.
13. [ ] Keeping the video of events for longer than the rest.
14. [ ] Downloading the video between two times, or of an event, as one MP4.
15. [ ] Home Assistant, without MQTT. See below.

After that: the iOS client.

The container image has only what runs: Beacon, the web client, the detector with its library, `ffmpeg`
and the Coral's driver. The model isn't in it. GitHub builds it, and publishes it from `main`.

## Home Assistant

Beacon doesn't need MQTT for it. The plan is a small integration of our own, in Python, that runs in
Home Assistant and talks to Beacon's API:

- Beacon gets a route that stays open and sends events as they start and end, so nothing has to ask
  again and again.
- Each camera becomes a camera in Home Assistant, with its picture and live video, and has a sensor for
  motion and one for each kind of thing it looks for, like a person.
- Notifications are automations there, with the event's picture.

A simpler start would be for Beacon to call a Home Assistant webhook when an event starts. That is enough
for notifications, but adds no cameras or sensors.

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
- **Moving cameras** from the web client (ONVIF).
- **Login,** and users who only see some cameras. Without it, whoever reaches Beacon sees everything.
- **Health:** a page with the state of the cameras, the disk and the detector, and metrics for Prometheus.

Nice to have:

- Settings in the web client. Beacon's are only in `beacon.toml`.
- Turning detection or recording of a camera on and off without a restart.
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
