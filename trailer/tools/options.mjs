// Renders still frames for the options page into options/.
import puppeteer from "puppeteer-core";
import { resolve } from "node:path";
const root = resolve(import.meta.dirname, ".."), g = `file://${root}/graphics`;
const browser = await puppeteer.launch({ executablePath: "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome", headless: true,
  args: ["--allow-file-access-from-files", "--force-color-profile=srgb", "--hide-scrollbars"] });
const page = await browser.newPage();
await page.setViewport({ width: 1920, height: 1080 });
async function shot(url, ms, file) {
  await page.goto(url, { waitUntil: "networkidle0" });
  await page.evaluate(() => window.ready);
  if (ms != null) await page.evaluate((m) => window.seek(m), ms);
  await page.screenshot({ path: `${root}/options/${file}.png` });
}
for (const bg of ["current", "soft", "faint", "flat"]) {
  await shot(`${g}/trailer.html?render=1&scene=intro&bg=${bg}`, 2600, `bg-${bg}-intro`);
  await shot(`${g}/clips.html?render=1&bg=${bg}`, 15500, `bg-${bg}-clip`);
}
const q = (o) => new URLSearchParams(o).toString();
await shot(`${g}/mock.html?${q({ bg: "soft", img: `${root}/options/tos-35.png`, bot: "I'm not freaked out by- it's...", top: "Já se nebojím – to je… jo, v pohodě! Fajn!" })}`, null, "film-tos");
await browser.close();
