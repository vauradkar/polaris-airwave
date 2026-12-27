# Plan: scrobbling + Flutter web at /flutter

Started 2026-12-26. Status legend: [ ] todo, [~] in progress, [x] done, [!] blocked.
Nothing is pushed anywhere. Work is committed locally with jj, one commit per part.

## Goal

1. Scrobble plays to a self-hosted ListenBrainz-compatible server (Koito), from the Android app and
   from the Flutter web build, through a relay in the RJ service (so browsers never call Koito).
2. Serve a minimal Flutter web build at `/flutter/` next to the untouched `polaris-web` at `/`.
   The Flutter web build gets RJ and scrobbling. `polaris-web` stays at upstream (zero patches).
3. Keep every fork easy to rebase on upstream (see "Fork-maintenance rules").

## Decisions already made

- Protocol: ListenBrainz `submit-listens` (decoupled from any one server). Server: Koito (Maloja is
  security-fix-only, its Rust successor can't take scrobbles yet).
- Relay lives in the RJ service (`polaris-rj`), reached at `/api/rj/v1/scrobble` through the existing
  Polaris gateway. It holds the Koito token and a durable retry queue. Clients never see the token.
- Flutter web: no pins/downloads/offline cache on web (no-op implementations), same-origin server
  URL, hash routing, no CDN dependency. Admin screens, waveform, stats, timeline, drag-and-drop and
  playlist import/export are NOT built (they stay in `polaris-web`).
- Shared login: the Flutter web build reads `polaris-web`'s `localStorage["current_user"]`
  (`{name, authToken, isAdmin}`) when it has no token of its own. Read-only; never writes it.
- Scrobble rule: send "playing now" at song start; send the listen after min(half the song, 4 min)
  of actual playback (ListenBrainz/Last.fm convention). RJ voice clips are never scrobbled. Songs
  under 30 s are not scrobbled.

## Relay API contract (shared by RJ service and the clients)

`POST /api/rj/v1/scrobble` (Bearer token as for every `/api/rj` call; the gateway supplies the user)

```json
{
  "listen_type": "single" | "playing_now",
  "listened_at": 1766800000,
  "client_id": "uuid-v4",
  "track": {
    "path": "mnt/Album/01 - Song.flac",
    "title": "Song",
    "artists": ["Artist A", "Artist B"],
    "album": "Album",
    "album_artists": ["Artist A"],
    "duration_seconds": 215,
    "track_number": 1,
    "year": 1972
  }
}
```

- `listened_at` is required for `single`, ignored for `playing_now` (Unix seconds, UTC).
- `client_id` makes `single` idempotent: the relay drops a repeat of the same (user, client_id).
- Responses: `202` accepted (queued or forwarded), `400` bad body, `403` the user is not in
  `RJ_SCROBBLE_USERS`, `503` scrobbling is not configured. Clients treat `503`/`403` as "disabled"
  and stop retrying; they retry network errors and `5xx` other than `503`.
- `GET /api/rj/v1/scrobble/status` -> `{"enabled": bool, "queued": n, "last_error": string|null}`.

RJ service config (all optional; off unless URL, token file and users are set):
`RJ_SCROBBLE_URL` (e.g. `http://koito:4110/apis/listenbrainz/1`), `RJ_SCROBBLE_TOKEN_FILE`,
`RJ_SCROBBLE_USERS` (comma-separated Polaris user names whose plays are forwarded).

## Fork-maintenance rules (apply to every part)

1. New code goes in new files/directories. Edits to upstream files are small hook points.
2. Every edit to an upstream file is listed in `FORK-PATCHES.md` of that repo (file, why, size).
3. Web/Android differences go behind interfaces chosen once in `main.dart` (composition root),
   with conditional imports, never `kIsWeb` checks scattered through screens.
4. One concern per jj commit, so each can be dropped or rebased alone.
5. Tests for every new unit; existing tests keep passing.

## Parts

| # | Part | Repo | Effort/agent | Depends on | Status |
|---|------|------|--------------|------------|--------|
| 1 | Koito service in compose + docs | root compose | me (small) | - | [x] running on :4110; needs API key (see log) |
| 2 | Scrobble relay in RJ service | polaris-rj | sonnet agent, medium | contract | [x] 283 tests; committed; not yet deployed |
| 3 | Flutter: platform seams (storage, media cache, pins, downloads) | polaris-android | sonnet agent, medium-high | - | [x] 159 tests pass; committed |
| 4 | Flutter: web platform bring-up (build, same-origin URL, hash routing, no-CDN, narrow layout) | polaris-android | sonnet agent, medium | 3 | [x] 168 tests; `./build-web.sh` -> build/web (43 MB); committed; not yet run in a browser |
| 5 | Flutter: scrobbler (play tracking, queue, relay client, settings) | polaris-android | sonnet agent, medium | contract, 3 | [x] 190 tests; committed; settings group under Settings > Scrobbling; not run on a device |
| 6 | Flutter web: shared login from polaris-web | polaris-android | me (small) | 4 | [x] 197 tests; reads localStorage `current_user` read-only, persists only after the server accepts it; committed |
| 7 | Deploy: /flutter in the Polaris web dir, build script, compose mount | root compose, polaris | me | 4 | [x] polaris rebuilt; `/flutter` and `/flutter/` -> 307 `/flutter/index.html` -> 200; bundle current. NOTE: after re-running build-web-bundle.sh, `docker-compose restart polaris` (bind mount goes stale) |
| 8 | Integration check (RJ + scrobble + login in a browser) and code review | all | me + review agent | 2,5,6,7 | [~] review done+fixed; browser + Koito e2e need the user |
| 9 | FORK-PATCHES.md per repo, update DESIGN.md/README, final commits | all | me | all | [x] |

Parallel plan: part 2 (polaris-rj) runs alongside parts 3/4 (polaris-android). Part 5 starts after 3.
Parts 3, 4, 5, 6 share one repo, so they run one after another, never at the same time.

## Log

- 2026-12-26: plan written.
- 2026-12-26: part 1 done. Koito runs in compose (image gabehf/koito, SQLite, UI http://localhost:4110, user `admin`,
  password in `secrets/koito-password`). The relay's RJ_SCROBBLE_* lines in docker-compose.yml are commented out until
  `secrets/koito-token` exists: log in to Koito, create an API key (Settings), save it in that file. The first image pull
  through docker-compose failed with an I/O error; `podman pull docker.io/gabehf/koito:latest` worked.
- 2026-12-26: parts 2 and 3 started as background agents (sonnet).
- 2026-12-26: finding for part 7: the running polaris image has NO web client (only /app/polaris; the web dir `./web`
  does not exist in the container). So part 7 must provide BOTH UIs: build `polaris-web` (Vite, `npm ci && npm run build`
  -> dist/) and the Flutter web build, and bind-mount them into the container (dist at the web dir, flutter build at
  `<web dir>/flutter`), starting polaris with `-w <web dir>` through a compose `command:` override. No image change needed.
- 2026-12-26: part 3 done and verified (159 tests, analyze unchanged at 17 pre-existing infos). Committed locally. pubspec.lock drift left uncommitted. Part 4 started.
- 2026-12-26: part 7 prep: `polaris-web` builds cleanly (`npm ci && npm run build` -> polaris-web/dist, 2.1 MB, references /assets/* so it must live at the web root; its working copy is unchanged).
- 2026-12-26: part 2 done and reviewed. Agent's rustfmt had reformatted 6 unrelated files and 3 hunks of config.rs; I reverted those so the patch is only the feature. Deviations accepted: relay has its own router merged in main.rs (api.rs untouched); client_id optional; 401/403 from Koito pauses and keeps retrying.
- 2026-12-26: part 4 done and verified (168 tests, analyze unchanged). Not yet booted in a browser (no Chrome here; /usr/bin/firefox exists). Residual external refs in the build: fonts.gstatic.com fallback-font fetch (harmless offline, unverified). Part 5 started.
- 2026-12-26: part 7: `./build-web-bundle.sh` builds polaris-web and the Flutter web app and assembles ./web-root
  (/ = polaris-web, /flutter/ = Flutter); compose mounts it at /web and starts polaris with `-w /web`.
  Found a real bug: `/flutter/` redirected to itself forever (Polaris's NormalizePath trims the trailing slash and
  ServeDir redirects a bare directory back to `dir/`). Fixed with a 6-line route `/flutter` -> `/flutter/index.html` in
  the polaris fork (+ test, + polaris/FORK-PATCHES.md), committed. Image rebuild/redeploy in progress.
- 2026-12-26: part 6 done (SharedLogin parser + `PlatformServices.readSharedLogin` seam; Manager takes an optional callback). Part 7 finished and verified with curl. Part 8: browser check still needs a human (no Chrome here); Koito end-to-end needs `secrets/koito-token`.
- 2026-12-26: part 8: code review (medium) found 4 real issues + nits; fixed: shared token only offered to the page's own origin; queue removes by id and is tied to server+user (blob v2); future `listened_at` clamped; 401/404 -> unavailable and no now-playing while unavailable; relay drops a listen after 8 consecutive 5xx. 200 Flutter tests, 16 scrobble tests. Not fixed (nits): per-user queue cap/last_error in relay; empty token-file message. Browser check and Koito end-to-end remain manual. Part 9 (FORK-PATCHES, DESIGN/README) done.
- 2026-12-27: wide layout: `lib/ui_wide/` (AdaptiveShell seam in platform_web `wrapApp`; sidebar | collection pane | now-playing pane; rail below 1000 px; phone UI below 720 px). Also fixed web-only crashes: `setAudioSource` on an empty playlist aborted startup; `1 << 32` == 0 under dart2js crashed the Albums tab. Polaris fork now sends Content-Type on audio (Firefox). Relay needs RJ_DEMO off.
