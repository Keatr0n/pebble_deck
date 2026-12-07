#!/usr/bin/env bash
# Publishes the committed code to the Pebble appstore as a new release of pebble_deck, using
# the version in package.json, then tags it. The release is live as soon as it uploads: the
# store has no review or draft step.
#
#   ./publish.sh "What changed"
#   ./publish.sh --screenshots "What changed"   # also replace the store's screenshots
#                                               # with store/emery_*.png
#
# Log in once first with `pebble login` (it opens a browser). The store listing itself
# (description, icons) is edited in the dashboard: https://appstore-api.repebble.com/dashboard
set -euo pipefail
script=$(realpath "$0")
cd "$(dirname "$script")"
# Always the flake's current tools, even from a dev shell opened before flake.nix changed
[[ -n ${PEBBLE_DECK_SHELL:-} ]] || PEBBLE_DECK_SHELL=1 exec nix develop -c "$script" "$@"

screenshots=()
if [[ ${1:-} == --screenshots ]]; then
  screenshots=(--screenshots store/emery_*.png --replace-screenshots)
  shift
fi
if [[ $# -ne 1 || -z $1 ]]; then
  echo 'Usage: ./publish.sh [--screenshots] "release notes"' >&2
  exit 1
fi
notes=$1
version=$(node -p 'require("./package.json").version')
tag=v$version

require_clean() {
  if [[ -n $(git status --porcelain) ]]; then
    git status --short >&2
    echo "$1" >&2
    exit 1
  fi
}

require_clean "Commit or stash your changes first, so the store gets exactly what's committed."
# The store also refuses a version it already has, but only after the build and upload
if git rev-parse -q --verify "refs/tags/$tag" >/dev/null; then
  echo "$tag is already published. Bump the version in package.json: the store won't take the same version twice." >&2
  exit 1
fi

pebble clean
pebble build
# The build's npm run rewrites package-lock.json when package.json's version moved without it
require_clean "The build changed the files above. Commit them and run this again."
# --non-interactive also means that if the listing isn't found (say, logged in to another
# account), publish stops instead of creating a second one, since there's no --description
pebble publish --non-interactive \
  --pbw "build/$(basename "$PWD").pbw" \
  --release-notes "$notes" \
  "${screenshots[@]}"

git tag -a "$tag" -m "$notes"
echo "Tagged $tag. Push it with: git push origin $tag"
