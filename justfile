set dotenv-load := true

default:
    @just --list

# Install the server and web client dependencies
install:
    cd server && blood pkg fetch
    cd web && pnpm install --frozen-lockfile

# Server and web client, both updating on changes (just dev 9000 5174 for other ports)
dev port="8080" vite="5173":
    #!/usr/bin/env bash
    trap 'kill $(jobs -p) 2>/dev/null; wait' EXIT
    trap 'exit 0' INT TERM
    (cd web && BEACON_VITE_PORT={{vite}} exec node_modules/.bin/vite --clearScreen false --logLevel warn) &
    cd server
    BEACON_PORT={{port}} BEACON_VITE=http://localhost:{{vite}} \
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

# Build the iOS app and open it in the simulator
ios simulator="iPhone 17":
    cd ios && xcodegen generate
    xcodebuild -quiet -project ios/Beacon.xcodeproj -scheme Beacon -derivedDataPath ios/build \
        -destination 'platform=iOS Simulator,name={{simulator}}' build
    xcrun simctl boot "{{simulator}}" 2>/dev/null || true
    open -a Simulator
    xcrun simctl install "{{simulator}}" ios/build/Build/Products/Debug-iphonesimulator/Beacon.app
    xcrun simctl launch "{{simulator}}" "$(defaults read "$PWD/ios/build/Build/Products/Debug-iphonesimulator/Beacon.app/Info" CFBundleIdentifier)"

# Test the iOS app
ios-test simulator="iPhone 17":
    cd ios && xcodegen generate
    xcodebuild -quiet -project ios/Beacon.xcodeproj -scheme Beacon -derivedDataPath ios/build \
        -destination 'platform=iOS Simulator,name={{simulator}}' test

# Build the iOS app and install it on an iPhone or iPad
ios-install device:
    cd ios && xcodegen generate
    xcodebuild -quiet -project ios/Beacon.xcodeproj -scheme Beacon -configuration Release \
        -derivedDataPath ios/build -destination 'id={{device}}' -allowProvisioningUpdates build
    xcrun devicectl device install app --device {{device}} ios/build/Build/Products/Release-iphoneos/Beacon.app

# Point vial dep at a local checkout for dev
vial-local path="../vial":
    #!/usr/bin/env bash
    set -euo pipefail
    abs=$(cd "{{path}}" && pwd)
    tmp=$(mktemp)
    trap 'rm -f "$tmp"' EXIT
    sed "s|\(Dep { name: \"vial\", source: \.Git { url: \"\)[^\"]*\"|\1file://$abs\"|" server/package.blood > "$tmp"
    mv "$tmp" server/package.blood
    cd server && blood pkg lock && blood pkg update vial

# Point vial dep to GitHub main
vial-remote:
    #!/usr/bin/env bash
    set -euo pipefail
    tmp=$(mktemp)
    trap 'rm -f "$tmp"' EXIT
    sed 's|\(Dep { name: "vial", source: \.Git { url: "\)[^"]*"|\1https://github.com/danielfrg/vial.git"|' server/package.blood > "$tmp"
    mv "$tmp" server/package.blood
    cd server && blood pkg lock && blood pkg update vial

# Pull the latest vial commit from its configured source
vial-update:
    cd server && blood pkg update vial
