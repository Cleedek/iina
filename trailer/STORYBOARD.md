# Trailer IINA Cleedek: scénář A "Večer u seriálu"

Délka cca 49 s. Formát 1920 x 1080, 60 fps.

Hotová grafika je ve složce `out/`:

| Soubor | Co to je | Jak použít |
|---|---|---|
| `animatic.mp4` | Celý trailer s šedými zástupnými záběry místo natočených klipů | Kontrola načasování |
| `01-intro.mp4` | Úvod s ikonou (4 s) | Na začátek |
| `c1-spustis.mov` ... `c6-na-miste.mov` | Popisky s průhledným pozadím (ProRes 4444) | Na stopu nad klip |
| `08-grid.mp4` | Seznam ostatních featur (8 s) | Po posledním klipu |
| `09-outro.mp4` | Závěr s ikonou a odkazem (4 s) | Na konec |

Zdrojová grafika je v `graphics/trailer.html`, texty se mění v ní a celé se to znovu vyrenderuje příkazem `node render.mjs`.

## Než začneš točit

**Testovací materiál** je připravený v `test-media/Nocni linka/`. Je to vymyšlený seriál "Noční linka", vyrobený od nuly, takže žádná autorská práva neřešíš.

| Soubor | Co v něm je |
|---|---|
| `S01E01/Nocni linka S01E01.mkv` | 80 s: prolog (0:00 až 0:06), intro (0:06 až 0:36), epizoda (0:36 až 1:20) |
| `S01E01/... .vi.srt` a `... .cs.srt` | Vietnamské a české titulky. Tvoje preferované jazyky jsou vi, cs, en, takže hlavní budou vietnamské |
| `S01E02/Nocni linka S01E02.mkv` | Stejné intro, jiné barvy a název epizody. Bez titulků |

- Intro najde IINA podle kapitoly s názvem `Intro`.
- V 0:50 je nápis `{\an8}` ("KONEČNÁ STANICE") současně s dialogem. To je moment pro klip 6.
- Epizody jsou každá ve své složce, aby si IINA k druhé nenačetla titulky první.
- Video je tiché (prázdná zvuková stopa). Hudba se přidává až ve střihu.
- Vše se znovu vyrobí příkazem `node make-episodes.mjs`.

**IINA.** Okno přes celou obrazovku nebo velké okno bez rušivých věcí v liště. Skryj ikony na ploše a notifikace (Nerušit).

**Screen Studio.**
- Nahrávat jen okno IINA (Window), ne celou obrazovku.
- Export 1920 x 1080, 60 fps.
- Automatické přiblížení na kliknutí zapnout, ale u klipů 4 a 5 (titulky) ho zmírni, ať je vidět celý obraz.
- Vyhlazení kurzoru zapnout, velikost kurzoru o kousek větší.
- Pozadí: tmavé, ladí s ikonou (černá až tmavě fialová).
- Natoč každý klip zvlášť a s rezervou 1 až 2 s na začátku a konci.

## Klipy

### Klip 1: Spustíš epizodu (0:04 až 0:08, 4 s)
- **Akce:** Ve Finderu chytni Epizodu 1, přetáhni ji na ikonu IINA v Docku nebo do okna. Video začne hrát.
- **Popisek:** `c1-spustis.mov` "Pustíš si epizodu…"

### Klip 2: Skip Intro (0:08 až 0:15, 7 s)
- **Příprava:** Automatic v sidebaru Skip Intro vypnutý.
- **Akce:** Intro hraje. Tlačítko Skip Intro se samo objeví (prvních 5 s je vidět i bez myši). Počkej asi 1,5 s, pak klikni. Video skočí za intro.
- **Popisek:** `c2-skip.mov` "Skip Intro." + "Z kapitol, ze SkipDB nebo z úseku, který si uložíš."

### Klip 3: Automaticky (0:15 až 0:20, 5 s)
- **Příprava:** Otevři pravý sidebar (najetím myší k pravé hraně okna), záložka Skip Intro, zapni Automatic.
- **Akce:** Otevři Epizodu 2. Intro se po krátké chvíli přeskočí samo, bez klikání. Myš nech v klidu.
- **Popisek:** `c3-auto.mov` "Nebo ať to přeskočí samo."
- **Tip:** Pokud se to nevejde do 5 s, ukaž jen přepnutí Automatic a samotný skok, mezi tím střih.

### Klip 4: Dvojité titulky (0:20 až 0:27, 7 s)
- **Příprava:** Epizoda 1 s `.vi.srt` a `.cs.srt` vedle sebe.
- **Akce:** Otevři video. Hlavní titulky jsou rovnou v tvém jazyce. Otevři sidebar Titulky: druhý jazyk je už vybraný jako sekundární. Zapni jeho zobrazení. Na obraze jsou oba.
- **Popisek:** `c4-dual.mov` "Dva jazyky. Už vybrané." + "Hlavní je ten tvůj, druhý čeká jako sekundární."
- **Pozor:** Popisek je dole vlevo, titulky jsou dole uprostřed. Zkontroluj, že se nepřekrývají. Jinak popisek posuň nahoru.

### Klip 5: Prohození (0:27 až 0:32, 5 s)
- **Akce:** V sidebaru Titulky klikni na tlačítko pro prohození pozic (nebo menu Titulky > Swap Subtitle Positions). Titulky si vymění místa.
- **Popisek:** `c5-swap.mov` "Prohoď je jedním klikem."

### Klip 6: Titulky na místě (0:32 až 0:37, 5 s)
- **Akce:** Přeskoč na 0:50 (nápis "KONEČNÁ STANICE" s tagem `{\an8}`). Titulek zůstane dole a nesrazí se s druhou stopou.
- **Popisek:** `c6-na-miste.mov` "Titulky zůstanou na svém místě." + "Žádné skákání nahoru a dolů."
- **Tip:** Je to nejméně vizuální moment. Pokud nevyzní, vyhoď ho a prodluž klip 5.

### Grid (0:37 až 0:45) a závěr (0:45 až 0:49)
Hotové, jen přiložit. Hudba by měla na gridu gradovat a v závěru dozní.

## Střih

Ve Final Cut, DaVinci Resolve nebo CapCut: klipy za sebe na hlavní stopu, popisky `.mov` na stopu nad ně ve stejném čase. Popisky mají vlastní nájezd a odjezd, nic se jim nenastavuje. Mezi klipy stačí rychlé prolínání (6 až 8 snímků).

Hudba: bez autorských práv, např. knihovna YouTube Audio Library nebo tvá licence (Artlist, Epidemic). Tempo kolem 100 až 120 BPM.

## Finální verze (natočeno 12. 12. 2026)

Pracovní složka je `~/Developer/iina-trailer` (mimo iCloud, aby se soubory neodsouvaly do cloudu).

- **Délka 50 s:** úvod 4 s, klipy 34 s (4, 7, 6, 7, 5, 5), seznam featur 8 s, závěr 4 s. Klip 3 má 6 s místo 5.
- **Výsledek:** `out/trailer.mp4`. Jen část s klipy: `out/clips.mp4`.
- **Znovu sestavit:** `node final.mjs` (asi 10 min). Kontrolní snímky: `node final.mjs stills 6.5 20.4`.
- **Kompozice:** `graphics/clips.html`. Okno IINA je v pevném rámu, přiblížení (kamera), kurzor a kliknutí se dopočítávají tam. Časy jsou v polích `CAM`, `CUR` a `CLICKS`.
- **Texty popisků:** `graphics/captions.js` (sdílí je `trailer.html` i `clips.html`).
- **Záznamy:** `clips/1.mov` až `clips/6.mov` (2560 x 1440, okno 1280 x 720 bodů, bez kurzoru). Nahrávač `tools/rec`, ovládání přehrávače `tools/mpv.py`, stisk tlačítka `tools/press`.
- **Epizody mají 5:12:** IINA hledá intro jen u videí dlouhých aspoň 5 minut, proto má každá epizoda za koncem děje 3:52 zastaveného obrazu.
- **Klip 1** (přetažení souboru na ikonu) je kreslená animace, ne záznam Finderu. Od otevření okna je to skutečný záznam.
- **Klip 3** používá "Start offset" 2 s, aby bylo vidět, že intro začne a samo se přeskočí. Po natáčení je nastavení IINA vrácené ze zálohy `iina-prefs-backup.plist`.

## Verze s filmem Charge a hudbou (13. 12. 2026)

- **Film:** "Charge" (Blender Studio, CC BY 4.0), stažený z Wikimedia Commons do `downloads/charge/`. Epizody vyrábí `node make-charge.mjs` do `test-media/Charge/` (rám 1920 x 1080, bez zvuku, dorovnané černou do 5:12, kapitoly Prolog / Intro 0:06 až 0:36 / Epizoda).
- **Titulky:** film nemá dialogy, repliky ve vi a cs jsou vymyšlené (v `make-charge.mjs`). Poděkování a "upraveno" je v závěru (`#outro .credit`).
- **Pozadí:** `graphics/backdrop.css`, varianta se volí `?bg=current|soft|faint|flat`, výchozí je `soft`.
- **Hudba:** `node music.mjs` vyrobí `out/music.wav` (vlastní syntéza, 120 BPM, zlomy na střizích). Výsledek s hudbou: `out/trailer-hudba.mp4`.
- **Panel titulků** byl při natáčení odscrollovaný, proto má kurzor v `clips.html` jiné souřadnice než v první verzi.
