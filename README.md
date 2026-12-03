# Forma themes

The catalogue [Forma](https://github.com/RAMRaiders/Forma) installs and updates themes and
add-ons from. On a Batocera box: Start → Interface → **Get more themes…**, and Start →
Add-ons → **Get more add-ons…**.

Forma reads [`catalogue.json`](catalogue.json) from this repository's `main` branch. Each
entry names a theme's package (a zip of the built theme) and its SHA-256. Forma refuses a
download whose hash differs, that holds another theme or version, or that cannot load, and only
then replaces an installed copy.

## Adding or updating a theme

Build the theme (for a theme made with `create-forma-theme`: `npm run build`), raise its
`version` in `theme.json` for an update, then:

```sh
scripts/publish.sh ../my-theme/dist
git commit -am "my-theme 1.2.0" && git push
```

`publish.sh` zips the folder, attaches it to the release `<id>-v<version>` here, and writes the
entry. Add `previews` (https:// pictures) by hand if you like. Every push runs
`scripts/check.mjs --download`, which fetches each package and checks its hash.

## An entry

```json
{
  "id": "neon",
  "name": "Neon",
  "version": "1.2.0",
  "author": "You",
  "description": "Bright lines on black.",
  "sdk": "^1",
  "permissions": ["system.power"],
  "previews": ["https://example.com/neon.png"],
  "download": "https://github.com/RAMRaiders/forma-themes/releases/download/neon-v1.2.0/neon-1.2.0.zip",
  "sha256": "…64 hex digits…"
}
```

The format and the checks are documented in Forma's `docs/theme-authoring.md`.

## Add-ons

`addons` lists Forma add-ons (see Forma's `docs/addons.md`) with the same fields as themes,
plus a `category`: `theme`, `scraper`, `music` or `tool`. `sdk` is the range in the add-on's
`addon.json`, `permissions` its own, and the package a zip with `addon.json` and its one JS file
at the root or in one folder. Forma checks the hash, the id and version inside, and the
manifest before it installs anything.

Themes for Forma's Godot UI are add-ons of the `theme` category: their package holds
`addon.json` and the Godot pack it names, and the entry gives the theme `contract` it was made
for instead of `sdk`:

```json
{ "id": "neon", "name": "Neon", "version": "1.0.0", "category": "theme", "contract": 1,
  "download": "https://github.com/…/neon-1.0.0.zip", "sha256": "…" }
```

An add-on with a **system part** (`"permissions": [..., "system"]`) runs scripts as root on the
user's machine. Forma installs those only from this catalogue, so review every script in such a
package before listing it, and pin its exact SHA-256.
