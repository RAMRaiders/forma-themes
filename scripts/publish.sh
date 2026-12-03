#!/usr/bin/env bash
# Adds a theme or an add-on to the catalogue, or updates its entry, from its built folder:
#
#   scripts/publish.sh ../my-theme/dist [preview.png…]
#
# Zips the folder, attaches the zip (and any preview pictures) to this repo's release
# <id>-v<version>, and writes the entry into catalogue.json: from the folder's theme.json into
# `themes`, or from its addon.json into `addons` (a Godot theme for Forma's UI is an add-on).
# Review and commit the change.
set -euo pipefail

dist="$(cd "${1:?usage: publish.sh <built theme folder>}" && pwd)"
here="$(cd "$(dirname "$0")/.." && pwd)"
shift
if [ -f "$dist/addon.json" ]; then
  manifest="$dist/addon.json"
  list=addons
elif [ -f "$dist/theme.json" ]; then
  manifest="$dist/theme.json"
  list=themes
else
  echo "publish: no addon.json or theme.json in $dist" >&2
  exit 1
fi

id="$(node -p "require('$manifest').id")"
version="$(node -p "require('$manifest').version")"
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
gh release create "$tag" "$zip" "$@" --title "$id $version" --notes "sha256 \`$sha256\`"
url="https://github.com/$repo/releases/download/$tag/$(basename "$zip")"
previews=""
for picture in "$@"; do
  previews="$previews https://github.com/$repo/releases/download/$tag/$(basename "$picture")"
done

MANIFEST="$manifest" LIST="$list" PREVIEWS="$previews" URL="$url" SHA="$sha256" CATALOGUE="$here/catalogue.json" node --input-type=module -e '
import { readFileSync, writeFileSync } from "node:fs";
const m = JSON.parse(readFileSync(process.env.MANIFEST, "utf8"));
const list = process.env.LIST;
const given = process.env.PREVIEWS.split(" ").filter(Boolean);
const file = process.env.CATALOGUE;
const catalogue = JSON.parse(readFileSync(file, "utf8"));
const entry = {
  id: m.id, name: m.name, version: m.version,
  ...(m.author ? { author: m.author } : {}),
  ...(m.description ? { description: m.description } : {}),
  ...(list === "addons" ? { category: m.category } : {}),
  ...(m.category === "theme" ? { contract: m.theme?.contract ?? 1 } : { sdk: m.sdk }),
  permissions: m.permissions ?? [], previews: given,
  download: process.env.URL, sha256: process.env.SHA
};
catalogue[list] ??= [];
const at = catalogue[list].findIndex((t) => t.id === m.id);
if (at >= 0 && !given.length) entry.previews = catalogue[list][at].previews ?? [];
if (at >= 0) catalogue[list][at] = entry; else catalogue[list].push(entry);
catalogue[list].sort((a, b) => a.id.localeCompare(b.id));
writeFileSync(file, JSON.stringify(catalogue, null, 2) + "\n");
'
node "$here/scripts/check.mjs"
echo "published $id $version; commit catalogue.json to make it live"
