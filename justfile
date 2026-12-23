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

# Run the server's tests
test:
    cd server && blood test

# Everything: tests, type checks and lint
check:
    cd server && blood test
    cd server && blood check
    cd server && blood lint
    cd web && pnpm check

# Build the web client (web/dist) and the server (server/beacon)
build:
    cd web && pnpm build
    cd server && blood build -o beacon
