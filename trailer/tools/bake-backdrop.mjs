// Saves each background variant as graphics/backdrop-<bg>.png (see graphics/backdrop.js).
import puppeteer from "puppeteer-core";
import { writeFileSync } from "node:fs";
import { resolve } from "node:path";
const g = resolve(import.meta.dirname, "../graphics");
writeFileSync(`${g}/bake.html`, `<!doctype html><style>:root{--violet:#7b4be6;--indigo:#5560e8;--blue:#3f8de6}
html,body{margin:0;width:1920px;height:1080px;overflow:hidden;background:#0b0b10}</style>
<link rel="stylesheet" href="backdrop.css"><body class="stage"><script src="backdrop.js"></script></body>`);
const browser = await puppeteer.launch({ executablePath: "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome", headless: true,
  args: ["--allow-file-access-from-files", "--force-color-profile=srgb"], protocolTimeout: 600000 });
const page = await browser.newPage();
await page.setViewport({ width: 1920, height: 1080 });
for (const bg of ["current", "soft", "faint"]) {
  await page.goto(`file://${g}/bake.html?live=1&bg=${bg}`, { waitUntil: "networkidle0" });
  await page.screenshot({ path: `${g}/backdrop-${bg}.png` });
  console.log("baked", bg);
}
await browser.close();
