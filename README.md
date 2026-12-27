# Polaris Airwave

[Polaris](https://github.com/agersant/polaris) with an AI radio host ("RJ"), scrobbling and a web app that works
on phones, tablets and desktops. This repo deploys it: one compose file, one `.env`.

| Service | What it is |
|---|---|
| `polaris` | Polaris server (a fork) serving the classic web UI at `/` and the Airwave web app at `/flutter/`; proxies `/api/rj/` to the RJ |
| `polaris-rj` | The radio host: writes and voices short shows between songs; relays scrobbles |
| `koito` | [Koito](https://github.com/gabehf/Koito), a self-hosted scrobble server (ListenBrainz-compatible) |
| `init`, `koito-setup` | One-shot containers that write the config and secrets and create Koito's API key |

## Try the demo

```sh
cp example.env .env
docker compose up -d
```

Open <http://localhost:5050> (or `/flutter/`) and sign in as `admin` / `demo`. It has three sample tracks and canned
radio shows, needs no API keys, and listens on this machine only. Koito is at <http://localhost:4110>
(`admin` / `demo1234`, Koito wants 8+ characters). Scrobbles are not forwarded in demo mode.

## Run it for real

Edit `.env` (every setting is explained in `example.env`):

1. `DEMO=false`, and your own `ADMIN_PASSWORD` and `KOITO_PASSWORD` (the stack will not start with the demo ones).
2. `MUSIC_DIR=/path/to/music`.
3. For a talking RJ, point `WRITER_*` and `TTS_*` at OpenAI-compatible endpoints (Gemini, OpenAI, Ollama, Kokoro ...).
4. `BIND_ADDRESS=0.0.0.0` to reach it from other devices, and put it behind HTTPS if it leaves your network.
5. `docker compose up -d`

Secrets are generated on first start into a Docker volume and read by the containers as files, so they do not
appear in the containers' environment. `docker compose down -v` deletes them (and your data).

## Scrobbling

Plays are reported through the RJ service to Koito (or any ListenBrainz-compatible server). Each user can set their
own token in the app (Settings > Scrobbling > Your scrobble token), so plays go to their own account. Users listed in
`SCROBBLE_USERS` use a shared token (made for you in Koito's first account) until they set one.

## Build from source

The images are built from the source repos checked out next to this one (`polaris/`, `polaris-web/`,
`polaris-android/`, `polaris-rj/`):

```sh
# in .env
COMPOSE_FILE=compose.yaml:compose.build.yaml
docker compose up -d --build
```

`WEB_STAGE=web-prebuilt` reuses `./web-root` from `./build-web-bundle.sh` instead of rebuilding both web UIs
inside Docker.

## More

- [docs/RELEASING.md](docs/RELEASING.md): publishing images, keeping the forks current with upstream
- [docs/plan-scrobble-and-flutter-web.md](docs/plan-scrobble-and-flutter-web.md): how scrobbling and the web app were built
