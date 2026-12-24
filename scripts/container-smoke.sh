#!/usr/bin/env bash
# Checks that a built image works: container-smoke.sh IMAGE
set -euo pipefail

image=$1
name=beacon-smoke-$$
here=$(mktemp -d)
trap 'docker rm --force "$name" >/dev/null 2>&1 || true; rm -rf "$here"' EXIT

# A camera that isn't there: Beacon has to start anyway.
cat > "$here/beacon.toml" <<'TOML'
[[cameras]]
id = "garden"
name = "Garden"
url = "rtsp://127.0.0.1:9/stream"
TOML
chmod -R a+rX "$here"
docker run --detach --name "$name" --publish 127.0.0.1::8080 --volume "$here:/config:ro" "$image" >/dev/null
address=http://$(docker port "$name" 8080/tcp)
for _ in $(seq 30); do
    curl --fail --silent "$address/healthz" >/dev/null && break
    sleep 1
done
curl --fail --silent --show-error "$address/healthz" >/dev/null || { docker logs "$name"; exit 1; }
page=$(curl --fail --silent --show-error "$address/")
grep -q Garden <<<"$page" || { echo "the page doesn't show the camera"; exit 1; }
script=$(grep -o '/assets/[^"]*\.js' <<<"$page" | head -1)
curl --fail --silent --show-error --output /dev/null "$address$script"
echo "ok: the server"

docker exec "$name" ffmpeg -version | head -1
docker exec "$name" curl --version | head -1

# A model file is needed, but nothing has to be found in it.
errors=$(docker exec "$name" sh -c '
    echo "not a model" > /tmp/model; echo "0 person" > /tmp/labels
    /app/detector/detector /tmp/model /tmp/labels cpu 2>&1 || true
    ls /usr/local/lib/libedgetpu.so.1
    ldd /usr/local/lib/libedgetpu.so.1 /app/detector/detector | grep "not found" || true')
grep -q "can't load the model" <<<"$errors" || { echo "the detector doesn't start: $errors"; exit 1; }
if grep -q "not found" <<<"$errors"; then echo "a library is missing: $errors"; exit 1; fi
echo "ok: the detector and the Coral's driver"

docker stop --time 10 "$name" >/dev/null
code=$(docker inspect --format '{{.State.ExitCode}}' "$name")
[ "$code" = 0 ] || { echo "stopped with $code"; docker logs "$name"; exit 1; }
echo "ok: it stops"
