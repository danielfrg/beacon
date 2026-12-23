# Plan

## Goal

```
web client ─┐
iOS client ─┼─ HTTP API ─ Beacon server (Blood) ─ Frigate ─ cameras
desktop?   ─┘
     └───────── live video, WebRTC ───────────────────┘
```

Clients only know Beacon's API. The server is the only part that knows Frigate's address and API.

## Proposed decisions

- **Beacon sits in front of Frigate.** Frigate keeps recording and detecting. Replacing it would mean
  writing camera ingest, recording and object detection in a pre-alpha language.
- **The API is the contract**, as in opencode: it is defined once, the server implements it, and the
  clients are generated from it. In Blood that is a `service` with `@derive(http.Api)`. The web app
  uses the same JSON API as iOS, so there are no Inertia pages.
- **Video doesn't pass through Beacon.** The server relays snapshots and the WebRTC setup messages;
  the video goes from Frigate to the client.
- **The web client is Svelte 5** with the shared design system, served by the Beacon server.

## Steps

1. [x] Blood installed, a program that runs.
2. [x] A web server that says hello.
3. [ ] A Laravel-like structure in `server/`:

   ```
   main.blood        starts the app
   bootstrap/        puts together settings, services and routes
   routes/           every route, in one place
   handlers/         one per resource: cameras, snapshots, health
   services/         what handlers use, replaceable in tests
   internal/         code that knows nothing about HTTP: settings, the Frigate client
   tests/            feature tests, through the routes
   ```

   Done when `/healthz` and one example resource work and each part has a test.
4. [ ] Cameras: read them from Frigate's config, `GET /api/cameras` and a snapshot for each. Every
   camera in Frigate's config shows up; none are named in the code.
5. [ ] Web client: the camera list, then one camera live over WebRTC, with snapshots as the fallback.
6. [ ] Container image and deployment.
7. [ ] iOS client: bring back the app from `main` and point it at Beacon's API.

## To find out early

- Step 3: how Blood namespaces map to folders.
- Step 4: whether an OpenAPI file can be produced from `@derive(http.Api)`, to generate the
  TypeScript and Swift clients.
- Step 5: relaying the WebRTC setup WebSocket through Blood's `http` package. If it is not ready,
  Frigate also has a plain HTTP endpoint for it.
