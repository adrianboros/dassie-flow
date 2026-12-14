// The demo deck: slides, keys, and scene players that replay a recorded run on the network view in
// step with the phone video of the same run. No build step, no dependencies.
import { NetworkView, parseLog } from "../network-view/network-view.js";

// The recorded run: run 2 of the run-through on 14 December 2026 (evidence/s7-2-run-through.md).
const LOG_URL = "../evidence/s7-2-capture/run2-view.jsonl";
// Wall-clock time of the phone video's first frame. Calibrated against two events seen on the phone
// (f02 shown paid at 89 s, payment sent 07:06:38.6; f03 shown paid at 201 s, sent 07:08:31.3).
const VIDEO_T0 = Date.parse("2026-12-14T07:05:10.0Z");
// Each scene: the part of the video to show and the part of the log it plays (by `seq`).
const SCENES = {
  d2: { from: 0, to: 123, seqFrom: 4, seqTo: 868 },
  d4: { from: 123, to: 211, seqFrom: 869, seqTo: Infinity },
};

let events = [];
const slides = [...document.querySelectorAll(".slide")];
const players = new Map();
let current = 0;

// --- scene player -----------------------------------------------------------------------------

class ScenePlayer {
  constructor(slide, scene) {
    this.slide = slide;
    this.scene = scene;
    this.video = slide.querySelector("video");
    this.nvEl = slide.querySelector(".nv-host");
    this.clock = slide.querySelector(".clock");
    this.video.addEventListener("loadedmetadata", () => this.rewind(), { once: true });
    if (this.video.readyState >= 1) this.rewind();
    this.video.addEventListener("seeking", () => this.sync(true));
    this.video.addEventListener("play", () => this.loop());
    slide.querySelector("[data-act=play]").onclick = () => this.toggle();
    slide.querySelector("[data-act=restart]").onclick = () => this.rewind();
    for (const b of slide.querySelectorAll("[data-rate]")) {
      b.onclick = () => {
        this.video.playbackRate = Number(b.dataset.rate);
        for (const o of slide.querySelectorAll("[data-rate]")) o.classList.toggle("on", o === b);
      };
    }
  }

  // A new view with what happened before the scene (no packets), then the scene from its start.
  reset() {
    this.view = new NetworkView(this.nvEl, { live: false, pulseMs: 900 });
    let i = 0;
    for (; i < events.length && events[i].seq < this.scene.seqFrom; i++) {
      if (events[i].kind !== "hop") this.view.push(events[i]);
    }
    this.i = i;
    this.lastWall = 0;
  }

  rewind() {
    this.video.pause();
    this.video.currentTime = this.scene.from;
    this.reset();
    this.sync();
  }

  toggle() {
    if (this.video.paused) {
      if (this.video.currentTime >= this.scene.to - 0.2) this.rewind();
      this.video.play();
    } else this.video.pause();
  }

  // Applies every event recorded up to the video's present moment. A jump back rebuilds the view.
  sync(seeked = false) {
    if (!this.view) return;
    const wall = VIDEO_T0 + this.video.currentTime * 1000;
    if (seeked && wall < this.lastWall) this.reset();
    while (this.i < events.length) {
      const ev = events[this.i];
      if (ev.seq > this.scene.seqTo || Date.parse(ev.rec) > wall) break;
      this.view.push(ev);
      this.i++;
    }
    this.lastWall = wall;
    const t = Math.max(0, this.video.currentTime - this.scene.from);
    this.clock.textContent = `${Math.floor(t / 60)}:${String(Math.floor(t % 60)).padStart(2, "0")} · ${new Date(wall).toISOString().slice(11, 19)} UTC`;
    if (this.video.currentTime >= this.scene.to) this.video.pause();
    this.slide.querySelector("[data-act=play]").textContent = this.video.paused ? "▶ Play" : "❚❚ Pause";
  }

  loop() {
    const tick = () => {
      this.sync();
      if (!this.video.paused) requestAnimationFrame(tick);
    };
    requestAnimationFrame(tick);
  }
}

// --- the topology slide: the network before any payment ----------------------------------------

function drawTopology() {
  const host = document.querySelector("#topology .nv-host");
  if (!host) return;
  const view = new NetworkView(host, { live: false });
  for (const ev of events) {
    if (ev.seq >= SCENES.d2.seqFrom) break;
    view.push(ev);
  }
}

// --- slides -------------------------------------------------------------------------------------

function show(n) {
  current = Math.max(0, Math.min(slides.length - 1, n));
  slides.forEach((s, i) => s.classList.toggle("active", i === current));
  for (const [s, p] of players) if (s !== slides[current]) p.video.pause();
  document.getElementById("page").textContent = `${current + 1} / ${slides.length}`;
  history.replaceState(null, "", `#${current + 1}`);
}

function fit() {
  const k = Math.min(innerWidth / 1600, innerHeight / 900);
  document.documentElement.style.setProperty("--k", k);
}

addEventListener("resize", fit);
addEventListener("keydown", (e) => {
  if (e.target.closest?.("button") && e.key === " ") e.preventDefault();
  const player = players.get(slides[current]);
  switch (e.key) {
    case "ArrowRight": case "PageDown": show(current + 1); break;
    case "ArrowLeft": case "PageUp": show(current - 1); break;
    case "Home": show(0); break;
    case "End": show(slides.length - 1); break;
    case " ": e.preventDefault(); player?.toggle(); break;
    case "r": player?.rewind(); break;
    case "n": document.body.classList.toggle("notes"); break;
    case "f": document.fullscreenElement ? document.exitFullscreen() : document.documentElement.requestFullscreen(); break;
    default: return;
  }
});

fit();
show(Number(location.hash.slice(1)) - 1 || 0);
try {
  events = parseLog(await (await fetch(LOG_URL)).text());
  drawTopology();
  for (const s of slides) if (s.dataset.scene) players.set(s, new ScenePlayer(s, SCENES[s.dataset.scene]));
} catch (err) {
  document.body.insertAdjacentHTML("beforeend", `<p class="load-error">The recorded run did not load (${err.message}). Serve the repository with <code>node presentation/serve.ts</code> and open <code>http://localhost:8765/presentation/</code>.</p>`);
}
