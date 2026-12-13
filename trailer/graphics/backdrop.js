// Adds the background (glow + grain) to every full-screen scene. Pick the look with ?bg=...
// The blurred glow is slow to draw on every frame, so renders use a baked image
// (graphics/backdrop-<bg>.png, made by tools/bake-backdrop.mjs). ?live=1 draws it for real.
const bgParams = new URLSearchParams(location.search);
const bg = bgParams.get("bg") || "soft";
document.documentElement.dataset.bg = bg;
for (const s of document.querySelectorAll(".stage, body.stage")) {
  s.insertAdjacentHTML("afterbegin", '<div class="backdrop"><div class="grain"></div></div>');
  if (!bgParams.has("live") && bg !== "flat") {
    const b = s.querySelector(".backdrop");
    b.classList.add("baked");
    b.style.backgroundImage = `url("backdrop-${bg}.png")`;
  }
}
