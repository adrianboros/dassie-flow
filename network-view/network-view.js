// The network view: nodes, peerings and what moved across them, drawn from an event stream in
// JSON lines (../notes/network-view-events.md). No framework, no server code: a page gives it
// events one at a time (live) or a whole log (replay) and it draws the same thing either way.
//
// Two parts:
//   NetworkModel  pure: apply(event) -> the draw operations that event causes, and the state
//                 they leave. Runs in Node (the tests) and in the browser. Never reorders:
//                 events are applied in the order given, each with its own source's time.
//   NetworkView   the SVG and the side panels: shows what the model's operations say, and
//                 stamps every element it makes with the `seq` of the event that caused it.

export const EVENT_VERSION = 1;
const SVG = "http://www.w3.org/2000/svg";

// ---------------------------------------------------------------------------------------------
// Model

export function formatAmount(a) {
  if (!a || a.value === undefined) return "";
  const scale = Number(a.assetScale ?? 0);
  let v = String(a.value);
  const neg = v.startsWith("-");
  if (neg) v = v.slice(1);
  v = v.padStart(scale + 1, "0");
  let whole = v.slice(0, v.length - scale);
  let frac = scale ? v.slice(v.length - scale).replace(/0+$/, "") : "";
  if (frac.length < 2 && scale >= 2) frac = frac.padEnd(2, "0");
  return `${neg ? "-" : ""}${whole}${frac ? "." + frac : ""} ${a.assetCode ?? ""}`.trim();
}

export function linkKey(a, b) {
  return a < b ? `${a}|${b}` : `${b}|${a}`;
}

export class NetworkModel {
  constructor() {
    this.events = []; // every event applied, in the order given
    this.nodes = new Map(); // id -> {id,label,role,asset,seq}
    this.links = new Map(); // key -> {a,b,kind,seq}
    this.hopCounts = new Map(); // key -> {count, last}
    this.unplaced = []; // hops between nodes the topology draws no link for
    this.totals = new Map(); // collection -> event
    this.quote = null;
    this.receipts = new Map(); // url -> event
    this.payments = new Map(); // attempt -> event
    this.settlement = []; // hub.op / hub.move / xrpl.tx events, in order
    this.run = null;
    this.ended = null;
    this.ops = []; // every operation, in order: the replay's script
  }

  /** Applies one event; returns the operations it causes (also appended to `this.ops`). */
  apply(ev) {
    const ops = [];
    const seq = ev.seq;
    this.events.push(ev);
    const op = (name, extra = {}) => ops.push({ op: name, seq, src: ev.src, ...extra });
    switch (ev.kind) {
      case "run.start":
        this.run = ev;
        op("banner", { mode: ev.replay ? "simulation-replay" : "run" });
        break;
      case "run.end":
        this.ended = ev;
        op("banner.end");
        break;
      case "topology":
        for (const n of ev.nodes) this.nodes.set(n.id, { ...n, seq });
        for (const l of ev.links) this.links.set(linkKey(l.a, l.b), { ...l, seq });
        op("topology", { nodes: ev.nodes.map((n) => n.id), links: ev.links.length });
        break;
      case "hop": {
        const key = linkKey(ev.from, ev.to);
        if (this.links.has(key) && this.nodes.has(ev.from) && this.nodes.has(ev.to)) {
          const c = this.hopCounts.get(key) ?? { count: 0, last: 0 };
          this.hopCounts.set(key, { count: c.count + 1, last: seq });
          op("hop", { from: ev.from, to: ev.to, key, count: c.count + 1 });
        } else {
          this.unplaced.push(ev);
          op("hop.unplaced", { from: ev.from, to: ev.to });
        }
        break;
      }
      case "quote":
        this.quote = ev;
        op("quote", { node: ev.payer, to: ev.receiver });
        break;
      case "consent":
        op("pulse", { node: ev.payer, what: "consent" });
        break;
      case "incoming.observed":
        this.receipts.set(ev.url, ev);
        op("receipt", { node: ev.node, url: ev.url });
        break;
      case "payment.status":
        this.payments.set(ev.attempt, ev);
        op("payment", { node: ev.payer, attempt: ev.attempt });
        break;
      case "totals":
        this.totals.set(ev.collection, ev);
        op("totals", { collection: ev.collection });
        break;
      case "hub.op":
      case "hub.move":
      case "xrpl.tx": {
        this.settlement.push(ev);
        const keys = (ev.touches ?? []).map((p) => linkKey(p[0], p[1])).filter((k) => this.links.has(k));
        op("settlement", { what: ev.kind, links: keys });
        break;
      }
      case "caption":
        op("caption", { explains: ev.explains !== false });
        break;
      default:
        op("unknown", { kind: ev.kind });
    }
    this.ops.push(...ops);
    return ops;
  }

  /** A short checksum (FNV-1a, 32 bit) of the operations so far: equal runs give equal digests. */
  digest() {
    let h = 0x811c9dc5;
    const s = JSON.stringify(this.ops);
    for (let i = 0; i < s.length; i++) {
      h ^= s.charCodeAt(i);
      h = Math.imul(h, 0x01000193) >>> 0;
    }
    return h.toString(16).padStart(8, "0");
  }
}

export function parseLog(text) {
  const events = [];
  for (const [i, line] of text.split("\n").entries()) {
    if (!line.trim()) continue;
    let e;
    try {
      e = JSON.parse(line);
    } catch {
      throw new Error(`line ${i + 1} is not JSON`);
    }
    if (e.v !== EVENT_VERSION) throw new Error(`line ${i + 1}: event version ${e.v}, expected ${EVENT_VERSION}`);
    events.push(e);
  }
  return events;
}

// ---------------------------------------------------------------------------------------------
// View

const el = (name, attrs = {}, parent) => {
  const e = document.createElementNS(SVG, name);
  for (const [k, v] of Object.entries(attrs)) e.setAttribute(k, v);
  if (parent) parent.appendChild(e);
  return e;
};
const h = (name, attrs = {}, text, parent) => {
  const e = document.createElement(name);
  for (const [k, v] of Object.entries(attrs)) e.setAttribute(k, v);
  if (text !== undefined) e.textContent = text;
  if (parent) parent.appendChild(e);
  return e;
};

// Where the topology draws each node (viewBox 1200 x 620). A node the topology event names that
// is not here is placed in a row below, so an unknown node is still shown.
const POS = {
  d8: [110, 130], d9: [110, 310], d10: [110, 490], fd: [330, 50],
  d5: [440, 310], d6: [790, 170], d7: [790, 450],
  hubD: [980, 60], hubX: [980, 560], xrpl: [1110, 310],
};

export class NetworkView {
  /** @param {HTMLElement} root  @param {{live?: boolean}} opts */
  constructor(root, opts = {}) {
    this.root = root;
    this.live = !!opts.live;
    this.model = new NetworkModel();
    this.pulseMs = opts.pulseMs ?? 1600;
    this.pos = new Map();
    this.build();
  }

  build() {
    const r = this.root;
    r.classList.add("nv");
    r.innerHTML = "";
    this.banner = h("div", { class: "nv-banner", "data-nv": "banner" }, "waiting for the first event", r);
    const main = h("div", { class: "nv-main" }, undefined, r);
    const left = h("div", { class: "nv-left" }, undefined, main);
    this.svg = el("svg", { viewBox: "0 0 1200 620", class: "nv-svg", role: "img", "aria-label": "Network view" }, undefined);
    left.appendChild(this.svg);
    this.gLinks = el("g", { class: "nv-links" }, this.svg);
    this.gNodes = el("g", { class: "nv-nodes" }, this.svg);
    this.gPackets = el("g", { class: "nv-packets" }, this.svg);
    this.caption = h("div", { class: "nv-caption", hidden: "" }, undefined, left);
    this.ticker = h("ol", { class: "nv-ticker", "aria-label": "Event log" }, undefined, left);
    const side = h("div", { class: "nv-side" }, undefined, main);
    this.panels = {};
    for (const [id, title] of [
      ["totals", "Amounts the harness holds"],
      ["quote", "Latest quote"],
      ["receipts", "Incoming payments seen at the receiver"],
      ["payments", "Outgoing payments seen at the payer"],
      ["settlement", "Settlement and the XRP Ledger"],
    ]) {
      const sec = h("section", { class: "nv-panel" }, undefined, side);
      h("h3", {}, title, sec);
      this.panels[id] = h("ul", { id: `nv-${id}` }, undefined, sec);
    }
    this.legend = h("p", { class: "nv-legend" }, "Lines are the topology's peerings. A line lights only when the hop feed reports a packet between its two nodes; a hop carries no amount, so none is drawn on a packet. Numbers beside a line count hops reported.", side);
    this.stamp(this.legend, "legend");
  }

  stamp(node, seq) {
    node.setAttribute("data-seq", String(seq));
    return node;
  }

  /** Applies one event (live) or a replayed one: model first, then what it draws. */
  push(ev) {
    const ops = this.model.apply(ev);
    this.tick(ev);
    for (const o of ops) this.draw(o, ev);
    return ops;
  }

  tick(ev) {
    const li = h("li", { "data-nv": "log", "data-seq": String(ev.seq), class: `nv-src-${ev.src}${ev.kind === "caption" ? " nv-explain" : ""}` });
    h("span", { class: "nv-seq" }, String(ev.seq).padStart(4, "0"), li);
    h("span", { class: "nv-time" }, ev.t ? ev.t.slice(11, 23) : "·", li);
    h("span", { class: "nv-badge" }, ev.src, li);
    h("span", { class: "nv-text" }, this.describe(ev), li);
    this.ticker.prepend(li);
    while (this.ticker.children.length > 200) this.ticker.lastChild.remove();
  }

  describe(ev) {
    switch (ev.kind) {
      case "hop": return `hop ${ev.from} → ${ev.to}`;
      case "quote": return `quote ${ev.payer}→${ev.receiver}: pays ${formatAmount(ev.debit)}, receives ${formatAmount(ev.receive)}`;
      case "incoming.observed": return `${ev.node} incoming ${ev.status}: received ${formatAmount(ev.received)}${ev.incoming ? " of " + formatAmount(ev.incoming) : ""}`;
      case "payment.status": return `${ev.payer} outgoing ${ev.state}: sent ${formatAmount(ev.sent)}`;
      case "totals": return `${ev.collection} progress ${formatAmount(ev.progress)}`;
      case "hub.op": return `${ev.node} ${ev.hub} hub ${ev.op} ${formatAmount(ev.amount)}${ev.purpose ? " (" + ev.purpose + ")" : ""}`;
      case "hub.move": return `${ev.node} ${ev.hub} hub ${ev.direction} ${ev.stage} ${formatAmount(ev.amount)}`;
      case "xrpl.tx": return `XRP Ledger ${ev.type} ${ev.from} → ${ev.to} ${formatAmount(ev.amount)} ${ev.result ?? ""}`;
      case "caption": return `EXPLANATION, not an observation: ${ev.text}`;
      case "run.start": return `run start: ${ev.run}`;
      case "run.end": return `run end${ev.reason ? ": " + ev.reason : ""}`;
      case "consent": return `${ev.payer} asked for consent`;
      case "topology": return `topology: ${ev.nodes.length} nodes, ${ev.links.length} lines`;
      default: return ev.kind;
    }
  }

  draw(o, ev) {
    const fn = this["draw_" + o.op.replace(/\./g, "_")];
    if (fn) fn.call(this, o, ev);
  }

  draw_banner(o, ev) {
    const replay = !this.live;
    const sim = !!ev.replay;
    this.banner.textContent = (sim
      ? `REPLAY OF A SIMULATION · seed ${ev.replay.seed} · Dassie ${ev.replay.commit} · `
      : replay ? "REPLAY OF A RECORDED RUN · not live · " : "LIVE · ") + `${ev.run}`;
    this.banner.dataset.mode = sim ? "simulation" : replay ? "replay" : "live";
    this.stamp(this.banner, ev.seq);
  }

  draw_banner_end(o, ev) {
    this.banner.textContent += ` · ended ${ev.t ?? ""}${ev.reason ? " (" + ev.reason + ")" : ""}`;
    this.stamp(this.banner, ev.seq);
  }

  draw_topology(o, ev) {
    this.gLinks.innerHTML = "";
    this.gNodes.innerHTML = "";
    this.pos.clear();
    let extra = 0;
    for (const n of ev.nodes) {
      const p = POS[n.id] ?? [110 + 170 * extra++, 600];
      this.pos.set(n.id, p);
    }
    for (const l of ev.links) {
      const a = this.pos.get(l.a), b = this.pos.get(l.b);
      if (!a || !b) continue;
      const g = el("g", { class: `nv-link nv-${l.kind}`, "data-nv": "link", "data-key": linkKey(l.a, l.b) }, this.gLinks);
      this.stamp(g, ev.seq);
      const d = this.curve(a, b, l);
      el("path", { d: d.path, class: "nv-line", id: `nv-p-${l.a}-${l.b}` }, g);
      const t = el("text", { x: d.mid[0], y: d.mid[1] - 6, class: "nv-count" }, g);
      t.textContent = "";
    }
    for (const n of ev.nodes) {
      const [x, y] = this.pos.get(n.id);
      const g = el("g", { class: `nv-node nv-role-${n.role}`, "data-nv": "node", "data-node": n.id, transform: `translate(${x},${y})` }, this.gNodes);
      this.stamp(g, ev.seq);
      el("rect", { x: -78, y: -30, width: 156, height: 60, rx: 12 }, g);
      const t1 = el("text", { y: -4, class: "nv-name" }, g); t1.textContent = n.label;
      const t2 = el("text", { y: 16, class: "nv-sub" }, g); t2.textContent = n.sub ?? "";
    }
  }

  // Curved links for the settlement lines, so they do not run through other nodes.
  curve(a, b, l) {
    const mid = [(a[0] + b[0]) / 2, (a[1] + b[1]) / 2];
    if (l.kind === "settles" && Math.abs(a[0] - b[0]) > 300) {
      const up = Math.min(a[1], b[1]) < 300;
      const c = [mid[0], up ? 10 : 610];
      return { path: `M${a[0]},${a[1]} Q${c[0]},${c[1]} ${b[0]},${b[1]}`, mid: [mid[0], (mid[1] + c[1]) / 2] };
    }
    return { path: `M${a[0]},${a[1]} L${b[0]},${b[1]}`, mid };
  }

  linkEl(key) {
    return this.gLinks.querySelector(`[data-key="${key}"]`);
  }

  lightLink(key, seq) {
    const g = this.linkEl(key);
    if (!g) return;
    g.classList.add("lit");
    g.dataset.lastSeq = String(seq);
    clearTimeout(g._t);
    g._t = setTimeout(() => g.classList.remove("lit"), this.pulseMs);
  }

  draw_hop(o, ev) {
    this.lightLink(o.key, ev.seq);
    const g = this.linkEl(o.key);
    g.querySelector(".nv-count").textContent = String(o.count);
    const path = g.querySelector("path");
    const [a, b] = [this.pos.get(o.from), this.pos.get(o.to)];
    // A dot travelling from `from` to `to`; no label, no size: a hop has no amount.
    const dot = el("circle", { r: 7, class: "nv-packet", "data-nv": "packet", cx: a[0], cy: a[1] }, this.gPackets);
    this.stamp(dot, ev.seq);
    const forward = path.id === `nv-p-${o.from}-${o.to}`;
    const len = path.getTotalLength?.() ?? 0;
    const t0 = performance.now(), dur = 700;
    const step = (t) => {
      const k = Math.min(1, (t - t0) / dur);
      const at = len ? path.getPointAtLength((forward ? k : 1 - k) * len) : { x: a[0] + (b[0] - a[0]) * k, y: a[1] + (b[1] - a[1]) * k };
      dot.setAttribute("cx", at.x);
      dot.setAttribute("cy", at.y);
      if (k < 1) requestAnimationFrame(step);
      else dot.remove();
    };
    requestAnimationFrame(step);
    this.pulseNode(o.from, ev.seq);
    this.pulseNode(o.to, ev.seq);
  }

  draw_hop_unplaced() {}

  pulseNode(id, seq) {
    const g = this.gNodes.querySelector(`[data-node="${id}"]`);
    if (!g) return;
    g.classList.add("pulse");
    clearTimeout(g._t);
    g._t = setTimeout(() => g.classList.remove("pulse"), this.pulseMs);
  }

  draw_pulse(o) { this.pulseNode(o.node, o.seq); }

  row(panel, key, text, seq, cls = "") {
    let li = panel.querySelector(`[data-row="${CSS.escape(key)}"]`);
    if (!li) {
      li = h("li", { "data-row": key, "data-nv": "row" }, undefined, panel);
    }
    li.className = cls;
    li.innerHTML = "";
    h("span", {}, text, li);
    h("small", {}, ` #${String(seq).padStart(4, "0")}`, li);
    this.stamp(li, seq);
    return li;
  }

  draw_totals(o, ev) {
    const target = ev.target ? ` of ${formatAmount(ev.target)}` : "";
    this.row(this.panels.totals, ev.collection, `${ev.collection}: ${formatAmount(ev.progress)} received${target}`, ev.seq);
  }

  draw_quote(o, ev) {
    const p = this.panels.quote;
    p.innerHTML = "";
    this.row(p, "q", `${ev.payer} → ${ev.receiver}: pays ${formatAmount(ev.debit)} for ${formatAmount(ev.receive)} delivered`, ev.seq);
    this.pulseNode(ev.payer, ev.seq);
  }

  draw_receipt(o, ev) {
    const text = `${ev.node}: ${ev.status}, received ${formatAmount(ev.received)}${ev.incoming ? " of " + formatAmount(ev.incoming) : ""}`;
    this.row(this.panels.receipts, ev.url, text, ev.seq);
    this.pulseNode(ev.node, ev.seq);
  }

  draw_payment(o, ev) {
    this.row(this.panels.payments, ev.attempt, `${ev.payer}: ${ev.state}, sent ${formatAmount(ev.sent)}${ev.receive ? " (receiver gets " + formatAmount(ev.receive) + ")" : ""}`, ev.seq);
    this.pulseNode(ev.payer, ev.seq);
  }

  draw_settlement(o, ev) {
    const li = h("li", { "data-nv": "row" }, undefined, this.panels.settlement);
    h("span", {}, this.describe(ev), li);
    h("small", {}, ` #${String(ev.seq).padStart(4, "0")}`, li);
    this.stamp(li, ev.seq);
    while (this.panels.settlement.children.length > 40) this.panels.settlement.firstChild.remove();
    for (const k of o.links) this.lightLink(k, ev.seq);
    const n = ev.node ?? ev.touches?.[0]?.[0];
    if (n) this.pulseNode(n, ev.seq);
  }

  draw_caption(o, ev) {
    this.caption.hidden = false;
    this.caption.textContent = "";
    h("strong", {}, "Explanation, not an observation. ", this.caption);
    h("span", {}, ev.text, this.caption);
    this.stamp(this.caption, ev.seq);
    this.caption.dataset.nv = "caption";
  }
}

// ---------------------------------------------------------------------------------------------
// Replay of a whole log: order is the log's order; pace follows each event's `rec` time (when the
// recorder received it), with gaps longer than `maxGapMs` shortened. `speed: 0` applies at once.

export class Replayer {
  constructor(view, events, opts = {}) {
    this.view = view;
    this.events = events;
    this.i = 0;
    this.speed = opts.speed ?? 1;
    this.maxGapMs = opts.maxGapMs ?? 1500;
    this.timer = null;
    this.onChange = opts.onChange ?? (() => {});
  }

  get done() { return this.i >= this.events.length; }

  step() {
    if (this.done) return;
    this.view.push(this.events[this.i++]);
    this.onChange(this);
  }

  play() {
    clearTimeout(this.timer);
    const next = () => {
      if (this.done) return this.onChange(this);
      this.step();
      if (this.done) return;
      if (this.speed === 0) return void (this.timer = setTimeout(next, 0));
      const a = Date.parse(this.events[this.i - 1].rec), b = Date.parse(this.events[this.i].rec);
      const gap = Math.min(this.maxGapMs, Math.max(0, (b - a) || 0)) / this.speed;
      this.timer = setTimeout(next, gap);
    };
    next();
  }

  pause() { clearTimeout(this.timer); }
}

if (typeof window !== "undefined") {
  window.NetworkView = NetworkView;
  window.NetworkModel = NetworkModel;
  window.Replayer = Replayer;
  window.parseNetworkLog = parseLog;
}
