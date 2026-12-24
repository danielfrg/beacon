# Beacon with everything it runs: the web client, the detector, ffmpeg and the Coral's driver. The
# detector's model isn't in it: it is a setting.

FROM node:26-trixie-slim@sha256:a74d637856659a6f5bb7e8e815a0c9c0be1901711ae0d0279c1e8a53e8d0c27e AS web
WORKDIR /src
RUN npm install --global pnpm@10.28.0
COPY web/package.json web/pnpm-lock.yaml ./
RUN pnpm install --frozen-lockfile
COPY web/ ./
RUN pnpm check && pnpm build

# Takes some minutes, so it is on its own: it is only built again when the script changes.
FROM debian:trixie-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS tflite
RUN apt-get update \
    && apt-get install --yes --no-install-recommends ca-certificates cmake g++ git make perl \
    && rm -rf /var/lib/apt/lists/*
COPY detector/build-tflite.sh /src/
RUN JOBS=$(nproc) /src/build-tflite.sh && rm -rf /root/.cache

FROM debian:trixie-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS build
ARG TARGETARCH
RUN apt-get update \
    && apt-get install --yes --no-install-recommends ca-certificates clang curl git libc6-dev lld \
    && rm -rf /var/lib/apt/lists/*
RUN set -eu; \
    version=0.0.19; \
    case "$TARGETARCH" in \
        amd64) arch=x86_64; sum=1ed9c1a22f26a5de04901a0cd2ac4e5dc86fc74dc1151231d30cc01f88a1b9c8 ;; \
        arm64) arch=arm64; sum=248d179c4d42c238a05ab8508b5de2c9ee32782290532274e8056393e46d1e90 ;; \
    esac; \
    curl --fail --silent --show-error --location --output /tmp/blood.tar.gz \
        "https://github.com/anomalyco/blood/releases/download/v$version/blood-$version-linux-$arch.tar.gz"; \
    echo "$sum  /tmp/blood.tar.gz" | sha256sum --check; \
    mkdir /opt/blood; \
    tar --extract --file /tmp/blood.tar.gz --directory /opt/blood --no-same-owner; \
    rm /tmp/blood.tar.gz
ENV PATH="/opt/blood:$PATH"
WORKDIR /src
COPY detector/ ./detector/
COPY --from=tflite /src/lib/ ./detector/lib/
RUN cd detector && blood build -o detector
COPY server/package.blood server/package.lock ./server/
RUN cd server && blood pkg fetch
COPY server/ ./server/
RUN cd server && blood build -o beacon

FROM mwader/static-ffmpeg:8.0@sha256:415a41fa3167b890b9703d20bd0f00bf1e9dab8a4b6c27fef1445b2bf5f1ab4a AS ffmpeg

# `docker build --target test .` runs the tests on Linux.
FROM build AS test
COPY --from=ffmpeg /ffmpeg /usr/local/bin/
RUN cd detector && blood test --engine vm && blood check
RUN cd server && blood test && blood check

# The version has to match TensorFlow Lite's. Only the library: installing the package asks questions.
FROM debian:trixie-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS coral
ARG TARGETARCH
RUN apt-get update && apt-get install --yes --no-install-recommends ca-certificates curl
RUN set -eu; \
    case "$TARGETARCH" in \
        amd64) sum=63fd00989d29160fa9894e115156a9abe456e88751fc9be89d26e4696200441b ;; \
        arm64) sum=eab8aa4576b4dbf738135d8094f32270b24117f77147d25cbe0f49d0144d85f2 ;; \
    esac; \
    curl --fail --silent --show-error --location --output /tmp/coral.deb \
        "https://github.com/feranick/libedgetpu/releases/download/16.0TF2.17.1-1/libedgetpu1-max_16.0tf2.17.1-1.bookworm_$TARGETARCH.deb"; \
    echo "$sum  /tmp/coral.deb" | sha256sum --check; \
    dpkg-deb --extract /tmp/coral.deb /tmp/coral; \
    mkdir /out; \
    cp /tmp/coral/usr/lib/*/libedgetpu.so.1.0 /out/libedgetpu.so.1

FROM debian:trixie-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979
RUN apt-get update \
    && apt-get install --yes --no-install-recommends ca-certificates curl libstdc++6 libusb-1.0-0 tzdata \
    && rm -rf /var/lib/apt/lists/* \
    && useradd --uid 1000 --create-home beacon \
    && install --directory --owner beacon /data
COPY --from=ffmpeg /ffmpeg /usr/local/bin/
COPY --from=coral /out/ /usr/local/lib/
RUN ldconfig
COPY --from=web /src/dist/ /app/web/
COPY --from=build /src/detector/detector /app/detector/
COPY --from=tflite /src/lib/ /app/detector/lib/
COPY --from=build /src/server/beacon /app/
ENV BEACON_CONFIG=/config/beacon.toml \
    BEACON_DETECTOR=/app/detector/detector \
    BEACON_HOST=0.0.0.0 \
    BEACON_PORT=8080 \
    BEACON_WEB=/app/web
ARG VCS_REF
LABEL org.opencontainers.image.source="https://github.com/danielfrg/beacon" \
      org.opencontainers.image.revision=$VCS_REF
WORKDIR /app
EXPOSE 8080
USER beacon
ENTRYPOINT ["/app/beacon"]
