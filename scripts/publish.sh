#!/usr/bin/env bash
# Adds a theme to the catalogue, or updates its entry, from its built folder:
#
#   scripts/publish.sh ../my-theme/dist
#
# Zips the folder, attaches the zip to this repo's release <id>-v<version>, and writes the
# entry (from the folder's theme.json) into catalogue.json. Review and commit the change.
set -euo pipefail

dist="$(cd "${1:?usage: publish.sh <built theme folder>}" && pwd)"
here="$(cd "$(dirname "$0")/.." && pwd)"
[ -f "$dist/theme.json" ] || { echo "publish: no theme.json in $dist" >&2; exit 1; }

id="$(node -p "require('$dist/theme.json').id")"
version="$(node -p "require('$dist/theme.json').version")"
tag="$id-v$version"
repo="$(gh repo view --json nameWithOwner -q .nameWithOwner)"

out="$(mktemp -d)"
trap 'rm -rf "$out"' EXIT
zip="$out/$id-$version.zip"
# Same bytes for the same files: sorted names, fixed times.
python3 - "$dist" "$zip" <<'PY'
import os, sys, zipfile
src, out = sys.argv[1], sys.argv[2]
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
    for root, dirs, files in os.walk(src):
        dirs.sort()
        for name in sorted(files):
            path = os.path.join(root, name)
            info = zipfile.ZipInfo(os.path.relpath(path, src), (1980, 1, 1, 0, 0, 0))
            info.compress_type = zipfile.ZIP_DEFLATED
            with open(path, "rb") as f:
                z.writestr(info, f.read())
PY
sha256="$(sha256sum "$zip" | cut -d' ' -f1)"

if gh release view "$tag" >/dev/null 2>&1; then
  echo "publish: release $tag exists; raise the version in theme.json" >&2
  exit 1
fi
gh release create "$tag" "$zip" --title "$id $version" --notes "sha256 \`$sha256\`"
url="https://github.com/$repo/releases/download/$tag/$(basename "$zip")"

DIST="$dist" URL="$url" SHA="$sha256" CATALOGUE="$here/catalogue.json" node --input-type=module -e '
import { readFileSync, writeFileSync } from "node:fs";
const m = JSON.parse(readFileSync(process.env.DIST + "/theme.json", "utf8"));
const file = process.env.CATALOGUE;
const catalogue = JSON.parse(readFileSync(file, "utf8"));
const entry = {
  id: m.id, name: m.name, version: m.version,
  ...(m.author ? { author: m.author } : {}),
  ...(m.description ? { description: m.description } : {}),
  sdk: m.sdk, permissions: m.permissions ?? [], previews: [],
  download: process.env.URL, sha256: process.env.SHA
};
const at = catalogue.themes.findIndex((t) => t.id === m.id);
if (at >= 0) entry.previews = catalogue.themes[at].previews ?? [];
if (at >= 0) catalogue.themes[at] = entry; else catalogue.themes.push(entry);
catalogue.themes.sort((a, b) => a.id.localeCompare(b.id));
writeFileSync(file, JSON.stringify(catalogue, null, 2) + "\n");
'
node "$here/scripts/check.mjs"
echo "published $id $version; commit catalogue.json to make it live"
