#!/usr/bin/env bash
# Pins the latest Amp CLI and desktop releases in amp-versions.json.
set -euo pipefail

pins="$(dirname "${BASH_SOURCE[0]}")/amp-versions.json"
base=https://static.ampcode.com

# The CLI publishes no checksums, so hash the download.
cli_version=$(curl -fsSL "$base/cli/cli-version.txt")
cli_hash=$(nix store prefetch-file --json --hash-type sha256 \
  "$base/cli/$cli_version/amp-linux-x64-baseline.gz" | jq -r .hash)

# The desktop app's hash comes from the apt index.
index=$(curl -fsSL "$base/linux/dists/stable/main/binary-amd64/Packages")
desktop_version=$(awk '/^Package: amp-desktop$/ { p = 1 } p && /^Version:/ { print $2; exit }' <<<"$index")
desktop_sha256=$(awk '/^Package: amp-desktop$/ { p = 1 } p && /^SHA256:/ { print $2; exit }' <<<"$index")
desktop_hash=$(nix hash convert --hash-algo sha256 --to sri "$desktop_sha256")

old=$(<"$pins")
jq -n \
  --arg cv "$cli_version" --arg ch "$cli_hash" \
  --arg dv "$desktop_version" --arg dh "$desktop_hash" \
  '{
    "amp-cli": { version: $cv, hash: $ch },
    "amp-desktop": { version: $dv, hash: $dh }
  }' >"$pins"

for app in amp-cli amp-desktop; do
  from=$(jq -r --arg a "$app" '.[$a].version' <<<"$old")
  to=$(jq -r --arg a "$app" '.[$a].version' "$pins")
  if [[ $from == "$to" ]]; then
    echo "$app: $to (unchanged)"
  else
    echo "$app: $from -> $to"
  fi
done
