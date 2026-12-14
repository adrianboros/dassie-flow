// The network view's feed: follows a running dev network and appends what it sees to one
// JSON-lines file, in the view's event format (../../notes/network-view-events.md). The harness's
// recorder tails the file. It reads only; it changes no node.
//
//   hops    each node's own packet stream (`subscribePackets`, owner RPC over the dev server's IPC
//           socket), as Dassie's dev server follows its nodes (apps/dev/src/collect.ts): a packet
//           sent to a peer is one hop, counted once. Only `from`, `to` and the sending node's own
//           time are kept: a hop has no amount, asset or packet type, and none is forwarded. The
//           far node is named by joining the packet's condition on both nodes (see below).
//   hub     each node's hub events (`subscribeHubEvents`): hold fundings (a node funding its payer
//           side hold toward a peer, which is how a settlement over a hub is made) and withdrawals,
//           and the node's own deposit/withdrawal moves.
//   xrpl    the dev XRP Ledger's transactions of the demo nodes' accounts (WebSocket `subscribe`).
//
// Usage (Node 26, from a scratch directory with Dassie's node_modules, see README.md):
//   node feed.ts <state-dir> <out.jsonl> <xrpl ws url> [dN ...]
// Each line is `{"src","t","kind",...}`; `t` is the source's own time.
import { createHash } from "node:crypto";
import { appendFileSync } from "node:fs";
import { RpcClient } from "@dassie/rpc";
import { ipcConnector } from "@dassie/rpc/ipc";

const [state, out, xrplUrl, ...argNodes] = process.argv.slice(2);
const nodes = argNodes.length ? argNodes : ["d5", "d6", "d7", "d8", "d9", "d10"];
const dir = `${process.env.XDG_RUNTIME_DIR ?? "/tmp"}/dassie-dev-${createHash("sha256").update(state).digest("hex").slice(0, 12)}`;

const iso = (ms: number | bigint | string) => new Date(Number(ms)).toISOString();
const j = (v: unknown) => JSON.stringify(v, (_k, x) => (typeof x === "bigint" ? x.toString() : x));
const write = (line: object) => appendFileSync(out, j(line) + "\n");
const log = (m: string) => console.error(`${new Date().toISOString()} ${m}`);
const hubOf = (scheme: string) => (scheme.endsWith("dsusd") ? "dsusd" : "xrp");
const HUBNODE = { xrp: "hubX", dsusd: "hubD" } as const;
const amount = (v: string | bigint, hub: string) =>
  // Hub events carry 6 decimals for the XRP hub (drops, S5.2); the DSUSD hub's scale is read from its status below.
  ({ value: String(v), assetCode: hub === "xrp" ? "XRP" : "USD", assetScale: hub === "xrp" ? 6 : (dsusdScale ?? 6) });
let dsusdScale: number | undefined;


// --- naming the far end of a hop ---------------------------------------------------------------
// At the pinned Dassie a packet's destination is `peer:<n>`, the node's own number for that peering
// (source: crates/dassie-connector/src/endpoint.rs, `EndpointId::Peer(u64)`), not a node ID, so the
// number alone does not say which node the packet went to (the dev server's collector looks it up
// by node ID and so cannot either: apps/dev/src/collect.ts, apps/dev/src/environment.ts). The feed
// names it the one way the nodes' own records allow (an inference, written into every hop line as
// `basis`): the receiving node records the same Prepare with the same execution condition, so the
// first packet seen leaving X on peering n and arriving at Y gives n -> Y; peering numbers are never
// reused (same file), so later packets on n need no join.
const peerNode = new Map<string, string>(); // `${node}:${n}` -> far node
const pendingOut = new Map<string, { node: string; n: string; t: string }>(); // condition -> sender record
const pendingIn = new Map<string, string>(); // condition -> receiving node
const waiting = new Map<string, string[]>(); // `${node}:${n}` -> times of hops not yet named
const emitHop = (from: string, to: string, t: string) =>
  write({ src: "hops", t, kind: "hop", from, to, basis: "peering number joined to the receiving node by the packet's condition" });
function learn(node: string, n: string, far: string) {
  const k = `${node}:${n}`;
  if (peerNode.has(k)) return;
  peerNode.set(k, far);
  log(`peering ${k} is ${far}`);
  for (const t of waiting.get(k) ?? []) emitHop(node, far, t);
  waiting.delete(k);
}
function outgoing(node: string, n: string, t: string, cond: string) {
  const k = `${node}:${n}`;
  const far = peerNode.get(k);
  if (far) return emitHop(node, far, t);
  waiting.set(k, [...(waiting.get(k) ?? []), t]);
  const rx = pendingIn.get(cond);
  if (rx && rx !== node) { pendingIn.delete(cond); return learn(node, n, rx); }
  pendingOut.set(cond, { node, n, t });
  if (pendingOut.size > 8192) pendingOut.delete(pendingOut.keys().next().value!);
}
function incoming(node: string, cond: string) {
  const tx = pendingOut.get(cond);
  if (tx && tx.node !== node) { pendingOut.delete(cond); return learn(tx.node, tx.n, node); }
  pendingIn.set(cond, node);
  if (pendingIn.size > 8192) pendingIn.delete(pendingIn.keys().next().value!);
}

// hub account number -> node, per hub, learned from each node's own hub status
const accountNode = new Map<string, string>();
const seenOps = new Set<string>();

async function follow(node: string) {
  for (;;) {
    const c = new RpcClient({ url: "ipc", connect: ipcConnector(`${dir}/${node}.sock`) });
    try {
      try {
        const { hubs } = await c.call("getHubStatus", {}) as any;
        for (const h of hubs) accountNode.set(`${hubOf(h.scheme)}:${h.account}`, node);
      } catch { /* a node with no hub (periphery nodes have one here; ignore otherwise) */ }
      // A packet's first event has no destination yet (it is not routed): the receiving side is
      // noted on that, the sending side when the destination appears. Each once per packet.
      const seenIn = new Set<string>(), seenOut = new Set<string>();
      const once = (set: Set<string>, key: string) => {
        if (set.has(key)) return false;
        set.add(key);
        if (set.size > 4096) set.delete(set.values().next().value!);
        return true;
      };
      const hops = c.stream("subscribePackets", {} as never, (ev: any) => {
        if (ev.event.case !== "packet") return;
        const p = ev.event.value;
        const key = `${p.trace?.epoch}:${p.trace?.sequence}`;
        const cond = Buffer.from(p.condition ?? []).toString("hex");
        // Only from, to and the node's own time of a packet leave this function: never an amount.
        if ((p.source.startsWith("peer:") || p.source.startsWith("btp:")) && once(seenIn, key)) incoming(node, cond);
        if (p.destination.startsWith("peer:") && once(seenOut, key)) outgoing(node, p.destination.slice(5), iso(p.receivedAtUnixMs), cond);
      }, { idleTimeoutMs: 3_600_000 });
      const hub = c.stream("subscribeHubEvents", {} as never, (ev: any) => {
        const { case: k, value: v } = ev.event ?? {};
        const hubName = hubOf(ev.scheme ?? "");
        if (k === "operation" && (v.kind === "hold-fund" || v.kind === "withdraw")) {
          const key = [hubName, v.height, v.signer, v.sequence, v.kind].join("|");
          if (seenOps.has(key)) return;
          seenOps.add(key);
          const signer = accountNode.get(`${hubName}:${v.signer}`) ?? `hub account ${v.signer}`;
          write({ src: "hub", t: iso(v.timestampUnixMs), kind: "hub.op", node: signer, hub: hubName, op: v.kind,
            amount: amount(v.amount, hubName), purpose: v.purpose || null, touches: [[signer, HUBNODE[hubName]]] });
        } else if (k === "move") {
          write({ src: "hub", t: iso(ev.observedAtUnixMs), kind: "hub.move", node, hub: hubName,
            direction: v.direction === 1 ? "deposit" : v.direction === 2 ? "withdrawal" : String(v.direction),
            stage: ({ 1: "started", 2: "done", 3: "failed", 4: "late", 5: "given up" } as Record<number, string>)[v.stage] ?? String(v.stage),
            amount: amount(v.amount, hubName), touches: [[node, HUBNODE[hubName]]] });
        }
      }, { idleTimeoutMs: 3_600_000 });
      await Promise.race([hops, hub]);
    } catch (e) { log(`${node}: ${(e as Error).message}`); }
    c.close();
    await new Promise((r) => setTimeout(r, 2000));
  }
}

// --- the XRP Ledger ---------------------------------------------------------------------------
async function watchXrpl() {
  // Account -> node name, from each node's own ledgers (owner RPC `listLedgers`).
  const byAccount = new Map<string, string>();
  for (const node of nodes) {
    const c = new RpcClient({ url: "ipc", connect: ipcConnector(`${dir}/${node}.sock`) });
    try {
      const r = await c.call("listLedgers", {}) as any;
      for (const l of r.ledgers ?? []) for (const a of [l.depositAddress].filter(Boolean)) byAccount.set(String(a), node);
    } catch (e) { log(`listLedgers ${node}: ${(e as Error).message}`); }
    c.close();
  }
  log(`xrpl accounts: ${[...byAccount].map(([a, n]) => `${n}=${a.slice(0, 8)}…`).join(" ")}`);
  for (;;) {
    const ws = new WebSocket(xrplUrl);
    await new Promise<void>((resolve) => {
      ws.onopen = () => ws.send(JSON.stringify({ id: 1, command: "subscribe", accounts: [...byAccount.keys()] }));
      ws.onmessage = (m) => {
        const r = JSON.parse(String(m.data));
        const tx = r.transaction ?? r.tx_json;
        if (r.type !== "transaction" || !tx) return;
        const name = (a?: string) => (a && byAccount.get(a)) || a;
        const amt = tx.Amount ?? tx.DeliverMax;
        const isXrp = typeof amt === "string";
        const hub = isXrp ? "xrp" : "dsusd";
        // The fake ledger's close time is seconds since 2000-01-01 (the XRP Ledger's epoch).
        const t = tx.date !== undefined ? iso((Number(tx.date) + 946684800) * 1000) : null;
        write({ src: "xrpl", t, kind: "xrpl.tx", type: tx.TransactionType, from: name(tx.Account), to: name(tx.Destination),
          amount: amt === undefined ? null : isXrp ? { value: String(amt), assetCode: "XRP", assetScale: 6 }
            : { value: String(amt.value), assetCode: amt.currency, assetScale: 0, decimal: true },
          result: r.meta?.TransactionResult ?? r.engine_result ?? null, hub, touches: [[name(tx.Account) && byAccount.has(tx.Account) ? name(tx.Account) : name(tx.Destination), HUBNODE[hub]], [HUBNODE[hub], "xrpl"]] });
      };
      ws.onclose = () => resolve();
      ws.onerror = () => resolve();
    });
    await new Promise((r) => setTimeout(r, 2000));
  }
}

for (const n of nodes) follow(n);
if (xrplUrl && xrplUrl !== "-") watchXrpl();
log(`feeding ${out} from ${nodes.join(",")}`);
await new Promise(() => {});
