set dotenv-load := true

default:
    @just --list

# Install the web client's dependencies
install:
    cd web && pnpm install --frozen-lockfile

# Server and web client, both updating on changes (just dev 9000 for another port)
dev port="8080":
    #!/usr/bin/env bash
    trap 'kill $(jobs -p) 2>/dev/null; wait' EXIT
    trap 'exit 0' INT TERM
    (cd web && exec node_modules/.bin/vite --clearScreen false --logLevel warn) &
    cd server
    BEACON_PORT={{port}} BEACON_VITE=http://localhost:5173 \
        watchexec --restart --exts blood -- blood run &
    # Stop both when one stops.
    while [ "$(jobs -pr | wc -l)" -eq 2 ]; do sleep 0.5; done

# Build the detector. The first time also TensorFlow Lite, which takes some minutes
detector:
    [ -d detector/lib ] || detector/build-tflite.sh
    cd detector && blood build -o detector

# What the detector sees in a photo, with a model and its labels
detect photo model labels:
    @ffmpeg -v error -i "{{photo}}" -frames:v 1 -f rawvideo -pix_fmt rgb24 \
        -vf "scale=320:320:force_original_aspect_ratio=decrease,pad=320:320:-1:-1" pipe:1 \
        | detector/detector "{{model}}" "{{labels}}" cpu

# Run the tests
test:
    cd server && blood test
    cd detector && blood test --engine vm

# Everything: tests, type checks and lint
check:
    cd server && blood test
    cd server && blood check
    cd server && blood lint
    cd detector && blood test --engine vm
    cd detector && blood check
    cd detector && blood lint
    cd web && pnpm check

# Build the web client (web/dist) and the server (server/beacon)
build:
    cd web && pnpm build
    cd server && blood build -o beacon
