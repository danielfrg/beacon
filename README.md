# Beacon

Beacon is an NVR application in Blood a [Frigate](https://frigate.video) replacement.

Beacon is being rebuilt: a server written in [Blood](https://github.com/anomalyco/blood), a web
client first, then iOS. Right now the server only says hello. See [PLAN.md](PLAN.md) for the steps.
The iOS app that talks to Frigate directly is on the `main` branch.

## Run the server

Install Blood (macOS 15+ on Apple Silicon needs the Xcode Command Line Tools), then:

```sh
cd server
blood run     # http://localhost:8080, Ctrl-C to stop
blood test
```

`blood build -o beacon` makes a single native binary.

If the Blood installer stops with `mv: invalid option -- 'h'`, GNU coreutils is ahead of the macOS
tools on your `PATH`. Run it as `PATH=/usr/bin:/bin:/usr/sbin:/sbin sh install.sh`.
