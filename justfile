set working-directory := "server"

default:
    @just --list

# Start the dev server, restarting on changes (just dev 9000 for another port)
dev port="8080":
    BEACON_PORT={{port}} watchexec --restart --exts blood -- blood run

# Run the tests
test:
    blood test

# Everything: tests, type check and lint
check:
    blood test
    blood check
    blood lint

# Build the server binary (server/beacon)
build:
    blood build -o beacon
