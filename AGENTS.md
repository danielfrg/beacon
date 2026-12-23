# Agent instructions

Beacon is a server and a set of clients for Frigate cameras: web first, then iOS, maybe desktop.
`PLAN.md` has the architecture and the order of work. Do one step at a time.

The Frigate source is in `~/code/frigate`. The earlier iOS app, which talks to Frigate directly, is
on `main`.

## Server (`server/`)

- Written in Blood, a pre-alpha language: don't guess syntax or library APIs. Run `blood guide`,
  `blood guide std` and `blood guide list`, or `blood show NAME` / `blood map --sig 'http.*'`.
- After edits run `blood test`. Before finishing run `blood check` and `blood lint` as well; advice
  about `http.*` and `tls.*` is about Blood's own packages.
- `toolchain` in `package.blood` pins the compiler. After changing it run `blood pkg update`.
- Keep the package in `server/`: Blood reads the whole package folder and refuses symlinks, so it
  can't share a folder with `node_modules`.
- A trap (index out of range, integer overflow) ends the whole server. Use the operations that fail
  instead (`get_view`, `checked_add`) on anything from a request or from Frigate.
- Blood's TLS is unaudited: serve plain HTTP behind a proxy that handles HTTPS.

## Design

- Content (camera imagery) is the hero; the UI stays out of the way. Dark-first, calm, well spaced.
- Glanceable: see all cameras at once, reach one camera in one tap.
- Be gentle on battery and bandwidth: no grid of simultaneous video decoders.
- Mostly read-only; any action that changes the server is explicit and clearly labelled.

Never include real hostnames, domains or IPs in the repo; use example.com and
RFC 5737 addresses in docs and tests.
