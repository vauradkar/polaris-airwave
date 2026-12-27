#!/usr/bin/env bash
# Builds polaris-web (served at /) and the Flutter web app (served at /flutter/) and assembles them
# in ./web-root, which docker-compose mounts as Polaris's web directory.
# Usage: ./build-web-bundle.sh [--skip-web] [--skip-flutter]
set -euo pipefail
cd "$(dirname "$0")"

skip_web=0
skip_flutter=0
for arg in "$@"; do
  case "$arg" in
    --skip-web) skip_web=1 ;;
    --skip-flutter) skip_flutter=1 ;;
    *) echo "unknown option: $arg" >&2; exit 2 ;;
  esac
done

if [ "$skip_web" = 0 ]; then
  (cd polaris-web && npm ci --no-audit --no-fund && npm run build)
fi
if [ "$skip_flutter" = 0 ]; then
  (cd polaris-android && ./build-web.sh)
fi

[ -f polaris-web/dist/index.html ] || { echo "polaris-web/dist is missing; run without --skip-web" >&2; exit 1; }
[ -f polaris-android/build/web/index.html ] || { echo "polaris-android/build/web is missing; run without --skip-flutter" >&2; exit 1; }

rm -rf web-root.new
mkdir web-root.new
cp -r polaris-web/dist/. web-root.new/
cp -r polaris-android/build/web web-root.new/flutter
rm -rf web-root.old
[ -d web-root ] && mv web-root web-root.old
mv web-root.new web-root
rm -rf web-root.old
echo "web-root ready: / = polaris-web, /flutter/ = Flutter web"
