// The browser demo must work without microphone, clipboard or network permissions.
import assert from "node:assert/strict";
import { readFile, stat } from "node:fs/promises";
import { join } from "node:path";
import { fileURLToPath } from "node:url";

const root = fileURLToPath(new URL("../docs/", import.meta.url));
const html = await readFile(join(root, "index.html"), "utf8");
const script = await readFile(join(root, "site.js"), "utf8");
const style = await readFile(join(root, "site.css"), "utf8");
const manifest = JSON.parse(await readFile(join(root, "site.webmanifest"), "utf8"));
assert.match(html, /<html lang="en/);
assert.equal([...html.matchAll(/<h1\b/g)].length, 1);
assert.match(html, /https:\/\/github.com\/tech-local\/voicedrop/);
assert.match(html, /href="#privacy">Privacy/);
assert.match(html, /No waiting for dictation\./);
assert.match(html, /Hold Fn/);
assert.doesNotMatch(html + script, /three-notes|peaks[.]js|Save sample|No transcript to correct|three-key|<audio/i);
assert.match(html, /<video[^>]+controls[^>]+preload="none"/);
assert.doesNotMatch(html, /autoplay/i);
assert.equal([...html.matchAll(/name="preview"/g)].length, 3);
for (const mode of ["voice","both","text"]) {
  assert.ok(html.includes('src="assets/mode-'+mode+'.png"'));
}
const plist = await readFile(new URL("../mac/Info.plist", import.meta.url), "utf8");
const version = plist.match(/CFBundleShortVersionString<\/key>\s*<string>([^<]+)/)[1];
assert.ok(html.includes("/releases/tag/v" + version + '">v' + version + "</a>"),"Check release link");
assert.match(html, /id="demo"/);
assert.ok(!/getUserMedia|mediaDevices/.test(html));
const primary = html.match(/<a class="download" href="([^"]+)".*?<\/a>/)[0];
assert.ok(primary.includes("Download for Mac"));
assert.equal(primary.match(/href="([^"]+)"/)[1],
  "https://github.com/tech-local/voicedrop/releases/latest/download/VoiceDrop.dmg");
assert.doesNotMatch(html, /awaiting signing|finish Apple signing|Build for Mac/);
assert.doesNotMatch(script, /getUserMedia|mediaDevices|navigator\.clipboard|sendBeacon|XMLHttpRequest|localStorage|document\.cookie/);
assert.match(style, /prefers-reduced-motion/);
assert.match(script,/document.hidden/);
assert.match(script,/animateUntil/);
assert.match(script,/prefers-reduced-motion/);
assert.match(style, /focus-visible/);
const ids = [...html.matchAll(/\sid="([^"]+)"/g)].map(x => x[1]);
assert.equal(ids.length, new Set(ids).size);
const assets = new Set([...html.matchAll(/\s(?:src|href)="([^"]+)"/g)].map(x => x[1]));
for (const x of style.matchAll(/url\(["']?([^"')]+)["']?\)/g)) assets.add(x[1]);
for (const icon of manifest.icons) assets.add(icon.src);
for (const file of ["key.js", "share.jpg"]) assets.add("assets/"+file);
for (let i=0; i<6; i++) assets.add("assets/fn"+i+".webp");
for (const ref of assets) {
  if (ref.startsWith("#")) { assert.ok(ids.includes(ref.slice(1)), "Missing anchor " + ref); continue; }
  if (ref.startsWith("https://")) continue;
  assert.ok(!ref.startsWith("/") && !ref.includes(".."), "Not a portable URL " + ref);
  const file = await stat(join(root,ref.split("?")[0]));
  assert.ok(file.size > 0 && file.isFile(), "Not a file " + ref);
}
console.log("PASS · page structure, local resources, manifest, keyboard and motion styles, no browser capture");
