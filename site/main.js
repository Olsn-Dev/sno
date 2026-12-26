// The one place to set when there is a public download. If it is emptied the page says "coming soon".
const DOWNLOAD_URL = "https://github.com/Olsn-Dev/sno/releases/latest/download/Sno.dmg";

const root = document.documentElement;
const reduced = matchMedia("(prefers-reduced-motion: reduce)");

if (DOWNLOAD_URL) {
  const link = document.querySelector("[data-download]");
  link.href = DOWNLOAD_URL;
  link.hidden = false;
  document.querySelector("[data-soon]").hidden = true;
}

// A missing or unplayable video leaves the poster with a line of text, never a broken player.
const video = document.querySelector("video");
function noVideo() {
  const poster = new Image();
  poster.src = video.poster;
  poster.alt = "Snø waving above the words: Let it settle.";
  video.replaceWith(poster);
  document.querySelector(".soon").hidden = false;
}
fetch(video.querySelector("source").src, { method: "HEAD" })
  .then((reply) => { if (!reply.ok) noVideo(); })
  .catch(() => {}); // Opened from disk: the player is left as it is.

if (!reduced.matches) {
  const hero = document.querySelector(".hero");
  let queued = false;
  function settle() {
    queued = false;
    const distance = hero.offsetHeight - innerHeight;
    const p = Math.min(1, Math.max(0, -hero.getBoundingClientRect().top / (distance * 0.8)));
    hero.style.setProperty("--p", p.toFixed(3));
  }
  const queue = () => { if (!queued) { queued = true; requestAnimationFrame(settle); } };
  addEventListener("scroll", queue, { passive: true });
  addEventListener("resize", queue);
  settle();

  const seen = new IntersectionObserver((entries) => {
    for (const entry of entries) {
      if (entry.isIntersecting) { entry.target.classList.add("in"); seen.unobserve(entry.target); }
    }
  }, { threshold: 0.12 });
  document.querySelectorAll(".reveal").forEach((section) => seen.observe(section));

  // Snow: a few flakes, more while the storm is on. It stops when the tab is hidden.
  const canvas = document.getElementById("snow");
  const context = canvas.getContext("2d");
  let width = 0, height = 0, frame = 0;
  const flakes = Array.from({ length: 80 }, () => ({ x: Math.random(), y: Math.random(), r: 0.8 + Math.random() * 2.2, v: 0.2 + Math.random() * 0.5, t: Math.random() * 6.3 }));
  function size() {
    const scale = Math.min(devicePixelRatio || 1, 2);
    width = innerWidth; height = innerHeight;
    canvas.width = width * scale; canvas.height = height * scale;
    context.setTransform(scale, 0, 0, scale, 0, 0);
  }
  function fall() {
    const storm = 1 - Number(hero.style.getPropertyValue("--p") || 0);
    const wind = scrollY < hero.offsetHeight ? storm * 2.2 : 0;
    context.clearRect(0, 0, width, height);
    context.fillStyle = getComputedStyle(root).getPropertyValue("--flake");
    context.globalAlpha = 0.75;
    for (const f of flakes) {
      f.t += 0.01;
      f.y = (f.y + (f.v * (1 + wind)) / height) % 1;
      f.x = (f.x + (Math.sin(f.t) * 0.25 + wind) / width + 1) % 1;
      context.beginPath();
      context.arc(f.x * width, f.y * height, f.r, 0, 7);
      context.fill();
    }
    frame = requestAnimationFrame(fall);
  }
  addEventListener("resize", size);
  document.addEventListener("visibilitychange", () => {
    cancelAnimationFrame(frame);
    if (!document.hidden) fall();
  });
  size();
  fall();
}
// A change of the motion setting takes effect by loading the page again.
reduced.addEventListener("change", () => location.reload());
