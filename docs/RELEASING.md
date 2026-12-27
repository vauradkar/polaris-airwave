# Releasing and fork maintenance

## What gets published

Two public images on ghcr.io (no credentials needed to pull):

- `ghcr.io/<owner>/polaris-airwave`: the Polaris fork + polaris-web + the Flutter web app (`Dockerfile`)
- `ghcr.io/<owner>/polaris-airwave-rj`: the RJ service (built from `polaris-rj/Dockerfile`)

Versions look like `<upstream Polaris version>-airwave.<n>`, for example `0.12.4-airwave.3`, so the tag says which
upstream release the fork sits on. (At the time of writing the forks sit on upstream master after `0.12.4` for
Polaris and `v0.8.5` for the app; upstream has not tagged since, so keep the last tag until it does.)

## Cutting a release

1. In each source repo, commit and note the commit hash. Put the hashes in `sources.env`
   (`POLARIS_REF`, `ANDROID_REF`, `RJ_REF`) and set `WEB_REF` to the upstream polaris-web tag that matches the
   Polaris version.
2. Commit `sources.env`, then tag this repo `v<version>` and push the tag. `.github/workflows/release.yml` scans
   for secrets, builds both images for amd64 and arm64 and pushes them.
3. Nothing is published until you push a tag.

## Keeping up with upstream

`polaris` and `polaris-android` are forks. Each has a `FORK-PATCHES.md` listing every edit to an upstream file;
new code lives in new files, so a rebase touches few lines. For each upstream release: fetch upstream, rebase the
fork's commits onto the new tag, run the tests, bump `sources.env`, release. `polaris-web` is not forked.

## Secrets

Never commit real secrets. `.gitignore` excludes `.env` and `secrets/`; `.gitleaks.toml` allows only the fake demo
values in `example.env` and `demo/`, and the release workflow fails on anything else it finds.
