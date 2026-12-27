#!/bin/sh
# First-run setup for the Polaris Airwave stack. Runs as one-shot containers (see compose.yaml):
#   init.sh init   renders Polaris's config and the secret files from the environment (.env) into the secrets
#                  volume, generating whatever the user did not provide; copies demo music in demo mode.
#   init.sh koito  creates the API key the scrobble relay uses in Koito (once).
# The app containers read the files, so the secrets never appear in their environment.
set -eu

S=/run/airwave
umask 022

say() { printf 'airwave-init: %s\n' "$*"; }
die() { printf 'airwave-init: ERROR: %s\n' "$*" >&2; exit 1; }

random() { head -c 32 /dev/urandom | od -An -tx1 | tr -d ' \n'; }

# Writes $2 to file $1 unless the file already has content (generated secrets stay stable across restarts).
keep() { [ -s "$1" ] || printf '%s' "$2" >"$1"; }

# toml_str: a TOML literal string; refuse characters that would break out of it.
toml_str() {
  case "$1" in *"'"*|*'
'*) die "values in .env must not contain a single quote or a newline" ;; esac
  printf "'%s'" "$1"
}

init() {
  mkdir -p "$S"
  DEMO="${DEMO:-false}"
  ADMIN_PASSWORD="${ADMIN_PASSWORD:-}"
  MOUNT_NAME="${MOUNT_NAME:-music}"
  KOITO_PASSWORD="${KOITO_PASSWORD:-demo1234}"

  if [ "$DEMO" != "true" ]; then
    case "$ADMIN_PASSWORD" in
      ""|demo|change-me) die "set ADMIN_PASSWORD in .env to something of your own (or DEMO=true to try the demo)" ;;
    esac
    case "${KOITO_PASSWORD:-}" in
      ""|demo|demo1234|change-me) die "set KOITO_PASSWORD in .env to something of your own" ;;
    esac
  fi
  [ -n "$ADMIN_PASSWORD" ] || ADMIN_PASSWORD=demo

  # Shared secret between Polaris and the RJ service, and the RJ service's own Polaris login.
  if [ -n "${GATEWAY_KEY:-}" ]; then printf '%s' "$GATEWAY_KEY" >"$S/gateway-key"; else keep "$S/gateway-key" "$(random)"; fi
  keep "$S/rj-service-password" "$(random)"
  [ "${#KOITO_PASSWORD}" -ge 8 ] || die "KOITO_PASSWORD must be at least 8 characters (Koito's rule)"
  printf '%s' "$KOITO_PASSWORD" >"$S/koito-password"
  printf '%s' "${WRITER_API_KEY:-}" >"$S/writer-api-key"
  printf '%s' "${TTS_API_KEY:-}" >"$S/tts-api-key"

  {
    echo "[[mount_dirs]]"
    echo "name = $(toml_str "$MOUNT_NAME")"
    echo "source = '/music'"
    echo
    echo "[[users]]"
    echo "name = 'admin'"
    echo "initial_password = $(toml_str "$ADMIN_PASSWORD")"
    echo "admin = true"
    echo
    echo "[[users]]"
    echo "name = 'rj-service'"
    echo "initial_password = $(toml_str "$(cat "$S/rj-service-password")")"
    echo "admin = false"
    # USERS="alice:secret,bob:hunter2": more (non-admin) users
    old_ifs=$IFS; IFS=,
    for entry in ${USERS:-}; do
      IFS=$old_ifs
      name=${entry%%:*}; pass=${entry#*:}
      [ -n "$name" ] && [ "$name" != "$entry" ] && [ -n "$pass" ] || die "USERS entries look like name:password"
      echo
      echo "[[users]]"
      echo "name = $(toml_str "$name")"
      echo "initial_password = $(toml_str "$pass")"
      echo "admin = false"
      IFS=,
    done
    IFS=$old_ifs
  } >"$S/polaris.toml"

  if [ "$DEMO" = "true" ] && [ -d /app/demo-music ] && [ -z "$(ls -A /music 2>/dev/null)" ]; then
    say "demo mode: copying sample music into /music"
    cp -r /app/demo-music/. /music/
  fi
  say "done"
}

koito() {
  force=${1:-}
  if [ -z "${SCROBBLE_URL:-}" ]; then say "scrobbling is off"; : >"$S/koito-token"; exit 0; fi
  if [ -s "$S/koito-token" ] && [ "$force" != "--force" ]; then say "koito token already exists"; exit 0; fi
  base=http://koito:4110/apis/web/v1
  jar=$(mktemp)
  tries=0
  until curl -fsS -o /dev/null "$base/config" 2>/dev/null; do
    tries=$((tries + 1)); [ "$tries" -lt 60 ] || die "Koito did not come up"
    sleep 2
  done
  user=${KOITO_USER:-admin}
  code=$(curl -s -o /dev/null -w '%{http_code}' -c "$jar" -X POST "$base/login" \
    -H 'content-type: application/json' \
    -d "$(jq -n --arg u "$user" --arg p "$(cat "$S/koito-password")" '{username:$u,password:$p}')")
  [ "$code" = "204" ] || [ "$code" = "200" ] || die "could not log in to Koito as $user (HTTP $code). If you changed KOITO_PASSWORD after the first start, Koito still has the old one."
  key=$(curl -fsS -b "$jar" -X POST "$base/user/apikeys" -H 'content-type: application/json' \
    -d '{"label":"polaris-airwave"}' | jq -r .key)
  [ -n "$key" ] && [ "$key" != "null" ] || die "Koito did not return an API key"
  printf '%s' "$key" >"$S/koito-token"
  rm -f "$jar"
  say "created a Koito API key for the scrobble relay"
}

case "${1:-}" in
  init) init ;;
  koito) shift; koito "$@" ;;
  *) die "usage: init.sh init | koito [--force]" ;;
esac
