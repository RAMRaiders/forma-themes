// Checks catalogue.json (its `themes` and `addons` lists) the way Forma reads it, so a bad entry is caught before users see it
// skipped: kebab-case ids, https URLs, a SHA-256 per package, each id once.
// With --download it also fetches every package and compares its hash.
import { createHash } from "node:crypto";
import { readFileSync } from "node:fs";

const file = new URL("../catalogue.json", import.meta.url);
const download = process.argv.includes("--download");
const catalogue = JSON.parse(readFileSync(file, "utf8"));
const problems = [];
const required = ["id", "name", "version", "sdk", "download", "sha256"];

for (const list of ["themes", "addons"]) {
  const entries = catalogue[list] ?? [];
  const seen = new Set();
  if (!Array.isArray(entries)) problems.push(`\`${list}\` must be a list`);
  for (const [i, t] of (Array.isArray(entries) ? entries : []).entries()) {
    const at = `${list}[${i}] (${t?.id ?? "no id"})`;
    // A theme add-on names the theme contract it was made for instead of an SDK range.
    const theme = list === "addons" && t.category === "theme";
    for (const key of required.filter((k) => !(theme && k === "sdk"))) {
      if (typeof t[key] !== "string" || !t[key])
        problems.push(`${at}: \`${key}\` is missing`);
    }
    if (list === "addons") {
      if (!["theme", "scraper", "music", "tool"].includes(t.category))
        problems.push(`${at}: \`category\` must be theme, scraper, music or tool`);
      if (theme && !Number.isInteger(t.contract))
        problems.push(`${at}: a theme gives its \`contract\`, a whole number`);
    }
    if (!/^[a-z0-9]+(-[a-z0-9]+)*$/.test(t.id ?? ""))
      problems.push(`${at}: the id must be kebab-case`);
    if (seen.has(t.id)) problems.push(`${at}: listed twice`);
    seen.add(t.id);
    if (!/^https:\/\//.test(t.download ?? ""))
      problems.push(`${at}: download must be https://`);
    if (!/^[0-9a-f]{64}$/i.test(t.sha256 ?? ""))
      problems.push(`${at}: sha256 must be 64 hex digits`);
    for (const p of t.previews ?? []) {
      if (!/^https:\/\//.test(p))
        problems.push(`${at}: preview ${p} must be https://`);
    }
    if (download && t.download) {
      const response = await fetch(t.download);
      if (!response.ok) {
        problems.push(`${at}: ${t.download} answers ${response.status}`);
        continue;
      }
      const hash = createHash("sha256")
        .update(Buffer.from(await response.arrayBuffer()))
        .digest("hex");
      if (hash !== t.sha256?.toLowerCase())
        problems.push(`${at}: the download's sha256 is ${hash}`);
    }
  }
}

if (problems.length > 0) {
  console.error(problems.join("\n"));
  process.exit(1);
}
console.log(
  `catalogue.json: ${(catalogue.themes ?? []).length} theme(s), ${(catalogue.addons ?? []).length} add-on(s), all well formed`,
);
