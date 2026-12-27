# syntax=docker/dockerfile:1
#
# The Polaris image: the Polaris fork (server), polaris-web at / and the Flutter web app at /flutter/.
# Build context is this repo with the source repos checked out beside it (polaris/, polaris-web/, polaris-android/):
# `docker build .` for a full build, or `--build-arg WEB_STAGE=web-prebuilt` to reuse ./web-root (see README).
# The RJ service has its own Dockerfile in polaris-rj/.

ARG WEB_STAGE=web-build

# ---- server ----------------------------------------------------------------------------------------------------
FROM rust:1.75-slim AS server
WORKDIR /build
RUN apt-get update && apt-get install -y pkg-config libssl-dev && rm -rf /var/lib/apt/lists/*
COPY polaris/ .
RUN cargo build --release

# ---- web UIs ---------------------------------------------------------------------------------------------------
FROM node:22-slim AS polaris-web
WORKDIR /build
COPY polaris-web/package.json polaris-web/package-lock.json ./
RUN npm ci --no-audit --no-fund
COPY polaris-web/ .
RUN npm run build

FROM ghcr.io/cirruslabs/flutter:3.38.3 AS flutter-web
WORKDIR /build
COPY polaris-android/ .
RUN flutter pub get && flutter build web --release --base-href /flutter/ --no-web-resources-cdn

FROM scratch AS web-build
COPY --from=polaris-web /build/dist/ /
COPY --from=flutter-web /build/build/web/ /flutter/

FROM scratch AS web-prebuilt
COPY web-root/ /

FROM ${WEB_STAGE} AS web

# ---- runtime ---------------------------------------------------------------------------------------------------
FROM debian:bookworm-slim
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates curl jq && rm -rf /var/lib/apt/lists/* \
    && useradd --system --uid 100 --no-create-home --shell /usr/sbin/nologin polaris \
    && mkdir -p /app /data /cache /web /music && chown 100:100 /data /cache
COPY --from=server /build/target/release/polaris /app/polaris
COPY --from=web / /web/
COPY docker/init.sh /app/init.sh
COPY demo/music /app/demo-music
RUN chmod +x /app/init.sh
USER 100:100
EXPOSE 5050
VOLUME ["/data", "/cache"]
CMD ["/app/polaris", "-f", "-c", "/run/airwave/polaris.toml", "--data", "/data", "--cache", "/cache", "--pid", "/tmp/polaris.pid", "--log-level", "info", "-w", "/web"]
