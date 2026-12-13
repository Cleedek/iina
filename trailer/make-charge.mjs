// Builds the two "episodes" the trailer plays, from the open movie Charge
// (Blender Studio, CC BY 4.0, downloads/charge/charge.webm from Wikimedia Commons).
// Changes made: letterboxed to 1920x1080, sound removed, black padding to 5:12
// (IINA looks for an intro only in videos of 5 minutes or more), chapters added,
// and our own made-up lines as English and Japanese subtitles (the film has no dialogue).
// Usage: node make-charge.mjs
import { execFileSync } from "node:child_process";
import { mkdirSync, writeFileSync } from "node:fs";
import { resolve } from "node:path";

const root = resolve(import.meta.dirname);
const src = `${root}/downloads/charge/charge.webm`;
const media = `${root}/test-media/Charge`;
const LENGTH = 312;
const ff = (args) => execFileSync("ffmpeg", ["-y", "-hide_banner", "-loglevel", "error", ...args], { stdio: "inherit" });

// [start, end, English, Japanese]. Seconds. Timed to the shots: guard 0:36, id card 0:40,
// old man 0:42, battery 0:48 to 0:56, robot wakes 0:58, alarm 1:02.
// English and Japanese, so the two subtitle tracks look clearly different on screen.
const LINES = [
  [37.0, 39.8, "A quiet night. Like always.", "今夜も静かだ。いつも通り。"],
  [40.2, 42.8, "The old card still works.", "古いカードはまだ使える。"],
  [43.2, 47.6, "Okay. Just one battery.", "よし。バッテリーを一つだけ。"],
  // Sign at the top plus (no full-width colon: with it IINA draws the kanji as empty boxes) a line at the same time, for "Keep subtitles in one place".
  [50.0, 54.5, "{\\an8}[DISPLAY: CHARGING STATION 7]", "{\\an8}[充電ステーション 7]"],
  [50.5, 53.8, "Come here, little one.", "こっちへおいで。"],
  [54.6, 57.6, "Just a little more…", "もう少しだ…"],
  [58.2, 61.8, "Oh no. Not now.", "まずい。今はやめろ。"],
  [62.4, 65.6, "Good robot… easy now.", "いい子だ…じっとしてろ。"],
  [66.0, 69.0, "Then we run.", "なら、走るしかない。"],
];
const CHAPTERS = [["Prolog", 0, 6], ["Intro", 6, 36], ["Epizoda", 36, LENGTH]];

const ts = (s) => {
  const ms = Math.round(s * 1000), p = (n, w = 2) => String(n).padStart(w, "0");
  return `${p(Math.floor(ms / 3600000))}:${p(Math.floor(ms / 60000) % 60)}:${p(Math.floor(ms / 1000) % 60)},${p(ms % 1000, 3)}`;
};
const srt = (col) => LINES.map((l, i) => `${i + 1}\n${ts(l[0])} --> ${ts(l[1])}\n${l[col]}\n`).join("\n");
const meta = ";FFMETADATA1\n" + CHAPTERS.map(([t, s, e]) => `\n[CHAPTER]\nTIMEBASE=1/1000\nSTART=${s * 1000}\nEND=${e * 1000}\ntitle=${t}\n`).join("");

mkdirSync(`${media}/S01E01`, { recursive: true }); mkdirSync(`${media}/S01E02`, { recursive: true });
writeFileSync(`${media}/chapters.txt`, meta);
const first = `${media}/S01E01/Charge S01E01.mkv`;
if (process.argv[2] !== "subs") {   // "node make-charge.mjs subs" rewrites only the subtitles
ff(["-i", src, "-f", "lavfi", "-i", "anullsrc=channel_layout=stereo:sample_rate=48000", "-i", `${media}/chapters.txt`,
    "-map", "0:v", "-map", "1:a", "-map_metadata", "2", "-map_chapters", "2",
    "-vf", `scale=1920:-2:flags=lanczos,pad=1920:1080:(ow-iw)/2:(oh-ih)/2:black,tpad=stop_mode=add:stop_duration=${LENGTH},fps=24`,
    "-t", String(LENGTH), "-c:v", "libx264", "-preset", "medium", "-crf", "17", "-pix_fmt", "yuv420p", "-c:a", "aac",
    "-metadata", "title=Charge S01E01", first]);
ff(["-i", first, "-map", "0", "-c", "copy", "-metadata", "title=Charge S01E02", `${media}/S01E02/Charge S01E02.mkv`]);
}
writeFileSync(`${media}/S01E01/Charge S01E01.en.srt`, srt(2));
writeFileSync(`${media}/S01E01/Charge S01E01.ja.srt`, srt(3));
// Episode 2 carries both languages inside the file (for the "extract subtitles" clip).
const e2 = `${media}/S01E02/Charge S01E02.mkv`, tmp = `${media}/S01E02/tmp.mkv`;
ff(["-i", e2, "-i", `${media}/S01E01/Charge S01E01.en.srt`, "-i", `${media}/S01E01/Charge S01E01.ja.srt`,
    "-map", "0:v", "-map", "0:a", "-map", "1", "-map", "2", "-c", "copy", "-c:s", "srt",
    "-metadata:s:s:0", "language=eng", "-metadata:s:s:0", "title=English",
    "-metadata:s:s:1", "language=jpn", "-metadata:s:s:1", "title=日本語", tmp]);
execFileSync("mv", [tmp, e2]);
console.log("episodes done");
