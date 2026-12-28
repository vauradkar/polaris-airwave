#!/usr/bin/env bash
# Publish a (SHA-1, jj-managed) repo's `main` to a SHA-256 GitHub repo.
#
# jj cannot talk to SHA-256 git repos, so each repo keeps a SHA-256 mirror next to it
# (<repo>.sha256/). Commits are converted with fast-export/fast-import; the mark files make
# every run incremental and deterministic, so hashes in the mirror are stable.
#
# Usage: scripts/publish-sha256.sh <repo-dir> [--push]
set -euo pipefail

src=$(cd "${1:?usage: $0 <repo-dir> [--push]}" && pwd)
mirror="$src.sha256"
branch=main

[ -d "$mirror/.git" ] || [ -d "$mirror/objects" ] || {
	git init --bare --object-format=sha256 -b "$branch" "$mirror"
	git -C "$mirror" remote add origin "$(git -C "$src" remote get-url origin)"
}
marks="$mirror/marks"
touch "$marks.src" "$marks.dst"

git -C "$src" fast-export --export-marks="$marks.src" --import-marks="$marks.src" "$branch" \
	| git -C "$mirror" fast-import --quiet --force --export-marks="$marks.dst" --import-marks="$marks.dst"

echo "mirror $mirror: $(git -C "$mirror" rev-parse "$branch") ($(git -C "$mirror" rev-list --count "$branch") commits)"
if [ "${2:-}" = "--push" ]; then
	git -C "$mirror" push -u origin "$branch"
fi
