// Builds two test episodes of a made-up series for filming the trailer.
// Each has chapters Prolog / Intro / Epizoda. Episode 1 gets Vietnamese and
// Czech subtitles next to it, including one sign line tagged {\an8}.
// Usage: node make-episodes.mjs
import puppeteer from "puppeteer-core";
import { execFileSync } from "node:child_process";
import { mkdirSync, rmSync, writeFileSync } from "node:fs";
import { resolve } from "node:path";

const FPS = 24;
const root = resolve(import.meta.dirname);
const media = `${root}/test-media/Nocni linka`;
const ff = (args) => execFileSync("ffmpeg", ["-y", "-hide_banner", "-loglevel", "error", ...args], { stdio: "inherit" });

// [start, end, Czech, Vietnamese]. Seconds.
const LINES = [
  [1.0, 3.4, "Poslední spoj dneska?", "Chuyến cuối hôm nay à?"],
  [3.8, 5.8, "Poslední. Nastupte si.", "Chuyến cuối. Lên xe đi."],
  [38.5, 41.2, "Kam vlastně jedete?", "Thật ra bạn đi đâu vậy?"],
  [41.6, 44.6, "Ještě nevím. Dokud nezačne svítat.", "Chưa biết. Cho đến khi trời sáng."],
  [45.0, 48.0, "Tak to máme stejnou cestu.", "Vậy thì chúng ta đi cùng đường."],
  // Sign line at the top plus dialogue at the same time: with "Keep subtitles
  // in one place" on, the sign stays at the bottom instead of jumping up.
  [50.0, 54.5, "{\\an8}[NÁPIS: KONEČNÁ STANICE]", "{\\an8}[BIỂN: GA CUỐI]"],
  [50.5, 53.8, "Tady to znám.", "Tôi biết chỗ này."],
  [56.0, 59.0, "Kdysi jsem tu býval každou noc.", "Ngày xưa đêm nào tôi cũng ở đây."],
  [60.0, 63.0, "A proč už ne?", "Sao giờ không nữa?"],
  [64.0, 67.5, "Město se změnilo. Já taky.", "Thành phố đã đổi khác. Tôi cũng vậy."],
  [69.0, 72.0, "Příští zastávka: Nábřeží.", "Trạm tiếp theo: Bến sông."],
  [73.5, 77.0, "Vystoupím tady. Díky za svezení.", "Tôi xuống đây. Cảm ơn đã cho đi nhờ."],
];

const CHAPTERS = [["Prolog", 0, 6], ["Intro", 6, 36], ["Epizoda", 36, 80]];

const ts = (s) => {
  const ms = Math.round(s * 1000);
  const p = (n, w = 2) => String(n).padStart(w, "0");
  return `${p(Math.floor(ms / 3600000))}:${p(Math.floor(ms / 60000) % 60)}:${p(Math.floor(ms / 1000) % 60)},${p(ms % 1000, 3)}`;
};
const srt = (col) => LINES.map((l, i) => `${i + 1}\n${ts(l[0])} --> ${ts(l[1])}\n${l[col]}\n`).join("\n");

const chapters = ";FFMETADATA1\n" + CHAPTERS.map(([title, s, e]) =>
  `\n[CHAPTER]\nTIMEBASE=1/1000\nSTART=${s * 1000}\nEND=${e * 1000}\ntitle=${title}\n`).join("");

const browser = await puppeteer.launch({
  executablePath: "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
  headless: true,
  args: ["--allow-file-access-from-files", "--force-color-profile=srgb", "--hide-scrollbars"],
});
const page = await browser.newPage();
await page.setViewport({ width: 1920, height: 1080, deviceScaleFactor: 1 });

for (const ep of [1, 2]) {
  const name = `Nocni linka S01E0${ep}`;
  const dir = `${media}/S01E0${ep}`;
  const frames = `${root}/frames/ep${ep}`;
  rmSync(frames, { recursive: true, force: true });
  mkdirSync(frames, { recursive: true });
  mkdirSync(dir, { recursive: true });

  await page.goto(`file://${root}/graphics/episode.html?ep=${ep}`, { waitUntil: "networkidle0" });
  await page.evaluate(() => window.ready);
  const total = (await page.evaluate(() => window.sceneDuration)) * FPS;
  for (let i = 0; i < total; i++) {
    await page.evaluate((ms) => window.seek(ms), (i * 1000) / FPS);
    await page.screenshot({ path: `${frames}/${String(i).padStart(5, "0")}.jpg`, type: "jpeg", quality: 92 });
  }

  writeFileSync(`${frames}/chapters.txt`, chapters);
  ff(["-framerate", String(FPS), "-i", `${frames}/%05d.jpg`,
      "-f", "lavfi", "-i", "anullsrc=channel_layout=stereo:sample_rate=48000",
      "-i", `${frames}/chapters.txt`, "-map_metadata", "2", "-map_chapters", "2",
      "-map", "0:v", "-map", "1:a", "-shortest",
      "-c:v", "libx264", "-crf", "18", "-pix_fmt", "yuv420p", "-c:a", "aac",
      "-metadata", `title=Noční linka S01E0${ep}`, `${dir}/${name}.mkv`]);

  if (ep === 1) {
    writeFileSync(`${dir}/${name}.vi.srt`, srt(3));
    writeFileSync(`${dir}/${name}.cs.srt`, srt(2));
  }
  rmSync(frames, { recursive: true, force: true });
  console.log(`${name}.mkv: ${total} frames`);
}

await browser.close();
