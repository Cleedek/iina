// Final cut: intro + the six recorded clips (graphics/clips.html) + feature list + outro.
// Usage: node final.mjs                 render the clips scene and join everything into out/trailer.mp4
//        node final.mjs stills 6.5 12    only save still frames of clips.html at those seconds (out/stills/)
import puppeteer from "puppeteer-core";
import { execFileSync } from "node:child_process";
import { mkdirSync, rmSync, writeFileSync } from "node:fs";
import { resolve } from "node:path";

// LANG_TRAILER=en makes the English cut (out/trailer-en.mp4), using out/en/ for the feature list and outro.
const LANG = process.env.LANG_TRAILER === "en" ? "en" : "cs";
const FPS = 60, root = resolve(import.meta.dirname), out = `${root}/out`;
const sfx = LANG === "en" ? "-en" : "";
const ff = (args) => execFileSync("ffmpeg", ["-y", "-hide_banner", "-loglevel", "error", ...args], { stdio: "inherit" });
// A fresh browser every CHUNK frames: one long session runs out of memory on the recorded frames and stalls.
const CHUNK = 250;
let browser, page;
async function launch() {
  if (browser) await browser.close();
  browser = await puppeteer.launch({
    executablePath: "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome", headless: true, protocolTimeout: 120000,
    args: ["--allow-file-access-from-files", "--force-color-profile=srgb", "--hide-scrollbars", "--mute-audio"],
  });
  page = await browser.newPage();
  await page.setViewport({ width: 1920, height: 1080, deviceScaleFactor: 1 });
  page.on("pageerror", (e) => console.error("page error:", e.message));
  await page.goto(`file://${root}/graphics/clips.html?render=1&lang=${LANG}`, { waitUntil: "networkidle0" });
  await page.evaluate(() => window.ready);
}
await launch();

const [mode, ...times] = process.argv.slice(2);
if (mode === "stills") {
  mkdirSync(`${out}/stills`, { recursive: true });
  for (const t of times) {
    await page.evaluate((ms) => window.seek(ms), Number(t) * 1000);
    await page.screenshot({ path: `${out}/stills/${t}.png` });
  }
  await browser.close();
  process.exit(0);
}

// Render the clips scene straight into ffmpeg.
const total = Math.round((await page.evaluate(() => window.sceneDuration)) * FPS);
const tmp = `${root}/frames/final${sfx}`;
const first = Number(process.env.FROM || 0);   // FROM=n resumes after a crash
if (!first) { rmSync(tmp, { recursive: true, force: true }); mkdirSync(tmp, { recursive: true }); }
for (let i = first; i < total; i++) {
  if (i > first && i % CHUNK === 0) await launch();
  await page.evaluate((ms) => window.seek(ms), (i * 1000) / FPS);
  await page.screenshot({ path: `${tmp}/${String(i).padStart(5, "0")}.jpg`, quality: 95 });  // JPEG: the grain makes PNG slow
  if (i % 300 === 0) console.log(`frame ${i}/${total}`);
}
await browser.close();
const enc = ["-r", String(FPS), "-c:v", "libx264", "-preset", "slow", "-tune", "grain", "-crf", "14", "-pix_fmt", "yuv420p", "-colorspace", "bt709", "-color_primaries", "bt709", "-color_trc", "bt709"];
ff(["-framerate", String(FPS), "-i", `${tmp}/%05d.jpg`, "-vf", "noise=alls=3:allf=t", ...enc, `${out}/clips${sfx}.mp4`]);  // grain against banding

// Join: intro, clips, feature list, outro. Re-encode each part the same way, then concatenate.
const parts = ["01-intro.mp4", `clips${sfx}.mp4`, `${LANG === "en" ? "en/" : ""}08-grid.mp4`, `${LANG === "en" ? "en/" : ""}09-outro.mp4`].map((f, i) => {
  const p = `${tmp}/part${i}.mp4`;
  ff(["-i", `${out}/${f}`, "-an", ...enc, p]);
  return p;
});
writeFileSync(`${tmp}/list.txt`, parts.map((p) => `file '${p}'`).join("\n"));
ff(["-f", "concat", "-safe", "0", "-i", `${tmp}/list.txt`, "-c", "copy", "-movflags", "+faststart", `${out}/trailer${sfx}.mp4`]);
console.log(`trailer${sfx}.mp4 done`);
