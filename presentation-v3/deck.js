// The demo deck: slides, keys, and scene players that replay a recorded run on the network view in
// step with the phone video of the same run. No build step, no dependencies.
import { NetworkView, parseLog } from "../network-view/network-view.js";

// The recorded runs and the scenes that replay them: scenes.js.
import { RUNS, SCENES, SCREENS } from "./scenes.js";

const runs = new Map(); // run key -> events
const slides = [...document.querySelectorAll(".slide")];
const players = new Map();
let current = 0;

// --- scene player -----------------------------------------------------------------------------

class ScenePlayer {
  constructor(slide, key) {
    this.slide = slide;
    this.key = key;
    this.scene = SCENES[key];
    this.events = runs.get(this.scene.run);
    this.t0 = Date.parse(RUNS[this.scene.run].t0);
    this.video = slide.querySelector("video");
    this.nvEl = slide.querySelector(".nv-host");
    this.clock = slide.querySelector(".clock");
    this.cutCard = slide.querySelector(".cut-card");
    this.video.addEventListener("loadedmetadata", () => this.rewind(), { once: true });
    if (this.video.readyState >= 1) this.rewind();
    this.video.addEventListener("seeking", () => this.sync(true));
    this.video.addEventListener("play", () => this.loop());
    slide.querySelector("[data-act=play]").onclick = () => this.toggle();
    slide.querySelector("[data-act=restart]").onclick = () => this.rewind();
    for (const b of slide.querySelectorAll("[data-rate]")) b.onclick = () => this.setRate(Number(b.dataset.rate));
    this.setRate(this.scene.rate ?? 1);
  }

  setRate(r) {
    this.video.playbackRate = r;
    for (const o of this.slide.querySelectorAll("[data-rate]")) o.classList.toggle("on", Number(o.dataset.rate) === r);
  }

  // A new view with what happened before the scene (no packets), then the scene from its start.
  reset() {
    this.view = new NetworkView(this.nvEl, { live: false, pulseMs: 900 });
    let i = 0;
    for (; i < this.events.length && this.events[i].seq < this.scene.seqFrom; i++) {
      if (this.events[i].kind !== "hop") this.view.push(this.events[i]);
    }
    this.i = i;
    this.lastWall = 0;
    this.endCut();
    this.cutsDone = new Set();
  }

  rewind() {
    this.video.pause();
    this.video.currentTime = this.scene.from;
    this.reset();
    this.sync();
  }

  toggle() {
    if (this.cutting) return this.finishCut();
    if (this.video.paused) {
      if (this.video.currentTime >= this.scene.to - 0.2) this.rewind();
      this.video.play();
    } else this.video.pause();
  }

  // A cut: pause, show the card (an explanation, not an observation), then jump past the cut.
  startCut(cut) {
    this.cutting = cut;
    this.video.pause();
    this.cutCard.hidden = false;
    this.cutCard.querySelector(".cut-text").textContent = cut.text;
    this.cutTimer = setTimeout(() => this.finishCut(), cut.holdMs);
  }

  finishCut() {
    const cut = this.cutting;
    if (!cut) return;
    this.cutsDone.add(cut);
    this.endCut();
    this.video.currentTime = cut.to;
    this.video.play();
  }

  endCut() {
    clearTimeout(this.cutTimer);
    this.cutting = null;
    if (this.cutCard) this.cutCard.hidden = true;
  }

  // Applies every event recorded up to the video's present moment. A jump back rebuilds the view.
  sync(seeked = false) {
    if (!this.view) return;
    const t = this.video.currentTime;
    const wall = this.t0 + t * 1000;
    if (seeked && wall < this.lastWall) {
      const done = this.cutsDone;
      this.reset();
      for (const c of done) if (c.to <= t) this.cutsDone.add(c);
    }
    while (this.i < this.events.length) {
      const ev = this.events[this.i];
      if (ev.seq > this.scene.seqTo || Date.parse(ev.rec) > wall) break;
      this.view.push(ev);
      this.i++;
    }
    this.lastWall = wall;
    const rel = Math.max(0, t - this.scene.from);
    this.clock.textContent = `${Math.floor(rel / 60)}:${String(Math.floor(rel % 60)).padStart(2, "0")} · ${new Date(wall).toISOString().slice(11, 19)} UTC`;
    if (!this.video.paused && !this.cutting) {
      const cut = this.scene.cuts?.find((c) => !this.cutsDone.has(c) && t >= c.at && t < c.to);
      if (cut) this.startCut(cut);
    }
    if (t >= this.scene.to) this.video.pause();
    this.paintScreen(t);
    this.slide.querySelector("[data-act=play]").textContent = this.video.paused && !this.cutting ? "▶ Play" : "❚❚ Pause";
  }

  // V3: which screen the phone shows now (SCREENS, scenes.js), drawn over the replay: a phone icon and
  // a ring on the node that owns the screen, the same colour round the phone and in its caption; the
  // App chip when the screen is the harness app, which is not a node. An explanation, not logged events.
  paintScreen(t) {
    const phone = this.slide.querySelector(".phone");
    if (!phone) return;
    this.cap ??= phone.appendChild(Object.assign(document.createElement("div"), { className: "phone-cap" }));
    this.chip ??= this.slide.querySelector(".play").appendChild(Object.assign(document.createElement("div"), { className: "app-chip" }));
    for (const g of this.nvEl.querySelectorAll(".screen-on")) g.classList.remove("screen-on");
    for (const g of this.nvEl.querySelectorAll(".nv-phone")) g.remove();
    const s = (SCREENS[this.scene.run] ?? []).find(([a, b]) => t >= a && t < b);
    const [, , kind, node, detail] = s ?? [];
    const g = node ? this.nvEl.querySelector(`[data-node="${node}"]`) : null;
    const name = g?.querySelector(".nv-name")?.textContent ?? node;
    let owner = "none", text = "";
    if (kind === "wallet" && g) { owner = "node"; text = `Wallet of ${name} · node ${node}`; }
    else if (kind === "door" && g) { owner = "node"; text = `Approval page · served by the ${name}`; }
    else if (kind === "app") { owner = "app"; text = `App (harness) · ${detail}`; }
    else if (kind === "tabs") text = "Switching tabs · the browser";
    phone.dataset.owner = owner;
    this.cap.textContent = text;
    this.cap.hidden = !text;
    this.chip.hidden = owner !== "app";
    this.chip.textContent = "App (harness)";
    if (owner === "node") {
      g.classList.add("screen-on");
      const NS = "http://www.w3.org/2000/svg";
      const icon = document.createElementNS(NS, "g");
      icon.setAttribute("class", "nv-phone");
      icon.setAttribute("transform", "translate(50,-70) scale(1.5)");
      icon.innerHTML = '<rect class="body" width="28" height="46" rx="6"/><rect class="screen" x="4" y="7" width="20" height="29" rx="2"/><circle cx="14" cy="41" r="2"/>';
      g.append(icon);
    }
  }

  loop() {
    const tick = () => {
      this.sync();
      if (!this.video.paused) requestAnimationFrame(tick);
    };
    requestAnimationFrame(tick);
  }

  // For checks: the digest of what the view has drawn, and how far the scene got.
  state() {
    return { scene: this.key, digest: this.view.model.digest(), ops: this.view.model.ops.length, lastSeq: this.events[this.i - 1]?.seq ?? 0, time: this.video.currentTime };
  }
}

// --- the topology slide: the network before any payment ----------------------------------------

function drawTopology() {
  const host = document.querySelector("#topology .nv-host");
  if (!host) return;
  const view = new NetworkView(host, { live: false });
  for (const ev of runs.get("s72")) {
    if (ev.seq >= SCENES.d2.seqFrom) break;
    view.push(ev);
  }
}

// --- slides -------------------------------------------------------------------------------------

function show(n) {
  current = Math.max(0, Math.min(slides.length - 1, n));
  slides.forEach((s, i) => s.classList.toggle("active", i === current));
  for (const [s, p] of players) if (s !== slides[current]) { p.endCut(); p.video.pause(); }
  document.getElementById("page").textContent = `${current + 1} / ${slides.length}`;
  history.replaceState(null, "", `#${current + 1}`);
  showNotes();
}

const isModule = (s) => s?.dataset.module !== undefined;

// S: skip a module. On a module slide, go to the slide after it; on the slide just before a module,
// jump over that module. Anywhere else, S does what → does.
function skipModule() {
  if (isModule(slides[current])) return show(current + 1);
  if (isModule(slides[current + 1])) return show(current + 2);
  show(current + 1);
}

// The notes panel below the stage: N toggles it; it holds a copy of the active slide's notes.
const notesPanel = Object.assign(document.createElement("div"), { id: "notes-panel" });
document.body.append(notesPanel);

function showNotes() {
  const aside = slides[current]?.querySelector(".notes");
  // Our own markup: each <br>-separated line of the note becomes a paragraph of its own.
  if (aside) notesPanel.innerHTML = aside.innerHTML.split(/<br\s*\/?>/i).map((l) => l.trim()).filter(Boolean).map((l) => `<p>${l}</p>`).join("");
  else notesPanel.textContent = "No notes for this slide.";
  notesPanel.scrollTop = 0;
}

function fit() {
  const on = document.body.classList.contains("show-notes");
  const panelH = on ? Math.round(innerHeight * 0.3) : 0;
  const availH = innerHeight - (on ? panelH + 40 : 0);
  const k = Math.min(innerWidth / 1600, availH / 900);
  const root = document.documentElement.style;
  root.setProperty("--k", k);
  root.setProperty("--ah", on ? `${availH}px` : "100vh");
  notesPanel.style.height = `${panelH}px`;
}

addEventListener("resize", fit);
addEventListener("keydown", (e) => {
  if (e.metaKey || e.ctrlKey || e.altKey) return;
  if (e.target.closest?.("button") && e.key === " ") e.preventDefault();
  const player = players.get(slides[current]);
  switch (e.key) {
    case "ArrowRight": case "PageDown": show(current + 1); break;
    case "ArrowLeft": case "PageUp": show(current - 1); break;
    case "Home": show(0); break;
    case "End": show(slides.length - 1); break;
    case " ": e.preventDefault(); player?.toggle(); break;
    case "r": player?.rewind(); break;
    case "s": skipModule(); break;
    case "c": show(slides.indexOf(document.getElementById("result"))); break;
    case "1": case "2": case "4": player?.setRate(Number(e.key)); break;
    case "n": document.body.classList.toggle("show-notes"); showNotes(); fit(); break;
    case "f": document.fullscreenElement ? document.exitFullscreen() : document.documentElement.requestFullscreen(); break;
    default: return;
  }
});

fit();
show(Number(location.hash.slice(1)) - 1 || 0);
try {
  const needed = new Set(["s72", ...slides.filter((s) => s.dataset.scene).map((s) => SCENES[s.dataset.scene].run)]);
  await Promise.all([...needed].map(async (k) => {
    const res = await fetch(RUNS[k].log);
    if (!res.ok) throw new Error(`${RUNS[k].log}: ${res.status}`);
    runs.set(k, parseLog(await res.text()));
  }));
  drawTopology();
  for (const s of slides) if (s.dataset.scene) players.set(s, new ScenePlayer(s, s.dataset.scene));
} catch (err) {
  document.body.insertAdjacentHTML("beforeend", `<p class="load-error">A recorded run did not load (${err.message}). Serve the repository with <code>node presentation-v3/serve.ts</code> and open <code>http://localhost:8765/presentation-v3/</code>.</p>`);
}

// For checks in a browser console: every scene's player state (see README.md, "Checks").
window.deck = { players: () => [...players.values()].map((p) => p.state()), player: (key) => [...players.values()].find((p) => p.key === key), show };
