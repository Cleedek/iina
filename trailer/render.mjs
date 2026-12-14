// Renders the trailer graphics frame by frame and encodes them with ffmpeg.
// Usage: node render.mjs            (everything)
//        node render.mjs grid c2    (only these scenes, then rebuild the animatic)
import puppeteer from "puppeteer-core";
import { execFileSync } from "node:child_process";
import { mkdirSync, rmSync, writeFileSync } from "node:fs";
import { resolve } from "node:path";

const FPS = 60;
const W = 1920, H = 1080;
const root = resolve(import.meta.dirname);
const page_url = `file://${root}/graphics/trailer.html`;
// LANG=en renders the English texts into out/en/ (intro has no words, so it is shared).
const LANG = process.env.LANG_TRAILER === "en" ? "en" : "cs";
const out = LANG === "en" ? `${root}/out/en` : `${root}/out`;
mkdirSync(out, { recursive: true });

// name, output file, transparent?
const SCENES = [
  ["intro", "01-intro.mp4", false],
  ["c1", "c1-spustis.mov", true],
  ["c2", "c2-skip.mov", true],
  ["c3", "c3-auto.mov", true],
  ["c4", "c4-dual.mov", true],
  ["c5", "c5-swap.mov", true],
  ["c6", "c6-na-miste.mov", true],
  ["grid", "08-grid.mp4", false],
  ["outro", "09-outro.mp4", false],
];

// Placeholder slots for the animatic: caption scene, slate label, what to film.
const SLOTS = [
  ["c1", "Klip 1", "Přetažení epizody, start přehrávání"],
  ["c2", "Klip 2", "Tlačítko Skip Intro, klik"],
  ["c3", "Klip 3", "Automatic zapnuto, intro se přeskočí samo"],
  ["c4", "Klip 4", "Dva titulky předvybrané, zapnutí sekundárních"],
  ["c5", "Klip 5", "Prohození pozic titulků"],
  ["c6", "Klip 6", "Řádek s {\\an8} zůstane dole"],
];

const only = process.argv.slice(2);
const ff = (args) => execFileSync("ffmpeg", ["-y", "-hide_banner", "-loglevel", "error", ...args], { stdio: "inherit" });

const browser = await puppeteer.launch({
  executablePath: "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
  headless: true,
  args: ["--allow-file-access-from-files", "--force-color-profile=srgb", "--hide-scrollbars"],
});
const page = await browser.newPage();
await page.setViewport({ width: W, height: H, deviceScaleFactor: 1 });

async function open(query) {
  await page.goto(`${page_url}?render=1&lang=${LANG}&${query}`, { waitUntil: "networkidle0" });
  await page.evaluate(() => window.ready);
}

for (const [name, file, alpha] of SCENES) {
  if (only.length && !only.includes(name)) continue;
  await open(`scene=${name}`);
  const seconds = await page.evaluate(() => window.sceneDuration);
  const frames = `${root}/frames/${name}`;
  rmSync(frames, { recursive: true, force: true });
  mkdirSync(frames, { recursive: true });
  const total = Math.round(seconds * FPS);
  for (let i = 0; i < total; i++) {
    await page.evaluate((ms) => window.seek(ms), (i * 1000) / FPS);
    // Alpha scenes need PNG; the rest use JPEG, because the background grain makes PNG very slow.
    const ext = alpha ? "png" : "jpg";
    await page.screenshot({ path: `${frames}/${String(i).padStart(5, "0")}.${ext}`, omitBackground: alpha, ...(alpha ? {} : { quality: 95 }) });
  }
  const input = ["-framerate", String(FPS), "-i", `${frames}/%05d.${alpha ? "png" : "jpg"}`];
  if (alpha) {
    ff([...input, "-c:v", "prores_ks", "-profile:v", "4444", "-pix_fmt", "yuva444p10le", "-alpha_bits", "16", "-vendor", "apl0", `${out}/${file}`]);
  } else {
    // Fine moving grain keeps the soft background gradients from banding after compression.
    ff([...input, "-vf", "noise=alls=3:allf=t", "-c:v", "libx264", "-preset", "slow", "-tune", "grain", "-crf", "14", "-pix_fmt", "yuv420p", "-movflags", "+faststart", `${out}/${file}`]);
  }
  console.log(`${file}: ${total} frames`);
}

// The animatic is a Czech-only planning aid.
if (LANG === "en") { await browser.close(); process.exit(0); }

// Animatic: intro, placeholder slates with captions on top, grid, outro.
const parts = [];
const tmp = `${root}/frames/animatic`;
rmSync(tmp, { recursive: true, force: true });
mkdirSync(tmp, { recursive: true });
const norm = ["-r", String(FPS), "-c:v", "libx264", "-crf", "18", "-pix_fmt", "yuv420p"];
ff(["-i", `${out}/01-intro.mp4`, ...norm, `${tmp}/00.mp4`]);
parts.push(`${tmp}/00.mp4`);
for (const [i, [scene, label, what]] of SLOTS.entries()) {
  const q = new URLSearchParams({ scene: "slate", label, what });
  await open(q.toString());
  await page.screenshot({ path: `${tmp}/slate${i}.png` });
  const mov = `${out}/${SCENES.find((s) => s[0] === scene)[1]}`;
  const part = `${tmp}/${String(i + 1).padStart(2, "0")}.mp4`;
  ff(["-loop", "1", "-framerate", String(FPS), "-i", `${tmp}/slate${i}.png`, "-i", mov,
      "-filter_complex", "[0][1]overlay=shortest=1", ...norm, part]);
  parts.push(part);
}
for (const f of ["08-grid.mp4", "09-outro.mp4"]) {
  const part = `${tmp}/${f}`;
  ff(["-i", `${out}/${f}`, ...norm, part]);
  parts.push(part);
}
writeFileSync(`${tmp}/list.txt`, parts.map((p) => `file '${p}'`).join("\n"));
ff(["-f", "concat", "-safe", "0", "-i", `${tmp}/list.txt`, "-c", "copy", "-movflags", "+faststart", `${out}/animatic.mp4`]);
console.log("animatic.mp4 done");

await browser.close();
