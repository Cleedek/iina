// Caption texts for the six clips. Used by trailer.html (overlay files) and clips.html (final cut).
const CAPTIONS_CS = {
  c1: { duration: 4, head: "Pustíš si epizodu…", soft: true },
  c2: { duration: 7, head: "Skip Intro.", sub: "Z kapitol, ze SkipDB nebo z úseku, který si uložíš." },
  c3: { duration: 6, head: "Nebo ať to přeskočí samo.", soft: true },
  // c4a: first part of clip 4 in the final cut, the panel opening when the cursor reaches the right edge.
  c4a: { duration: 2.6, head: "Sidebar vyjede sám.", sub: "Stačí najet myší k pravé hraně okna." },
  c4: { duration: 7, head: "Dva jazyky. Už vybrané.", sub: "Hlavní je ten tvůj, druhý čeká jako sekundární." },
  c5: { duration: 5, head: "Prohoď je jedním klikem." },
  c6: { duration: 5, head: "Vytáhni titulky z videa.", sub: "Vloženou stopu uložíš jako .srt jedním klikem." },
  c7a: { duration: 2.8, head: "Původní IINA: jeden dlouhý seznam.", soft: true },
  c7b: { duration: 5.2, head: "U nás titulky najdeš.", sub: "Filtr podle jazyka, hledání a řazení výsledků." },
  c8: { duration: 7, head: "Minimální ovládání.", sub: "Jen tenká linka průběhu. Zbytek ovládáš klávesnicí." },
};

const CAPTIONS_EN = {
  c1: { duration: 4, head: "Start an episode…", soft: true },
  c2: { duration: 7, head: "Skip Intro.", sub: "From chapters, from SkipDB, or from a range you save." },
  c3: { duration: 6, head: "Or let it skip on its own.", soft: true },
  c4a: { duration: 2.6, head: "The sidebar slides out.", sub: "Just move the mouse to the right edge of the window." },
  c4: { duration: 7, head: "Two languages. Already picked.", sub: "Yours is the main one, the other waits as secondary." },
  c5: { duration: 5, head: "Swap them with one click." },
  c6: { duration: 5, head: "Pull subtitles out of the video.", sub: "Save an embedded track as .srt with one click." },
  c7a: { duration: 2.8, head: "Original IINA: one long list.", soft: true },
  c7b: { duration: 5.2, head: "Here you find the right one.", sub: "Filter by language, search and sort the results." },
  c8: { duration: 7, head: "Minimal controls.", sub: "Just a thin progress line. The rest is on the keyboard." },
};

// ?lang=en picks the English texts; Czech is the default.
const LANG = new URLSearchParams(location.search).get("lang") === "en" ? "en" : "cs";
const CAPTIONS = LANG === "en" ? CAPTIONS_EN : CAPTIONS_CS;
