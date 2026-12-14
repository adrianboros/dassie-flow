// The network view's feed: follows a running dev network and appends what it sees to one
// JSON-lines file, in the view's event format (../../notes/network-view-events.md). The harness's
// recorder tails the file. It reads only; it changes no node.
//
//   hops    each node's own packet stream (`subscribePackets`, owner RPC over the dev server's IPC
//           socket), as Dassie's dev server follows its nodes (apps/dev/src/collect.ts): a packet
//           sent to a peer is one hop, counted once. Only `from`, `to` and the sending node's own
//           time are kept: a hop has no amount, asset or packet type, and none is forwarded. The
//           far node is the node's own `destination_node` for the peering (hop-naming.ts).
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
import { HopNamer } from "./hop-naming.ts";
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
  // Hub events carry the hub's own amounts at six decimals, drops of XRP or millionths of a token
  // (source: Dassie proto/dassie/owner/v1/hub_member.proto, SubscribeHubEventsRequest).
  ({ value: String(v), assetCode: hub === "xrp" ? "XRP" : "USD", assetScale: 6 });


// --- naming the far end of a hop ---------------------------------------------------------------
// A packet's `destination` is `peer:<n>`, the node's own number for the peering, and the stream also
// reports `destination_node`, that peer's node ID (source: Dassie proto/dassie/owner/v1/debug.proto,
// `Packet`, at revision 610efe75). hop-naming.ts looks it up in the demo nodes' own IDs, read from
// each node's `getBasicState`. No join across nodes' streams; see that file.
const namer = new HopNamer((line) => write(line), iso);
async function learnNodeIds() {
  for (const node of nodes) {
    for (let tries = 0; ; tries++) {
      const c = new RpcClient({ url: "ipc", connect: ipcConnector(`${dir}/${node}.sock`) });
      try {
        const r = await c.call("getBasicState", {}) as any;
        c.close();
        if (r.nodeId) { namer.setNodeId(node, r.nodeId); log(`${node} is ${r.nodeId}`); break; }
      } catch (e) { c.close(); if (tries > 30) throw e; }
      await new Promise((r) => setTimeout(r, 1000));
    }
  }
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
      const hops = c.stream("subscribePackets", {} as never, (ev: any) => {
        if (ev.event.case !== "packet") return;
        // Only from, to and the node's own time of a packet leave this: never an amount.
        namer.onPacket(node, ev.event.value);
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

await learnNodeIds();
for (const n of nodes) follow(n);
if (xrplUrl && xrplUrl !== "-") watchXrpl();
log(`feeding ${out} from ${nodes.join(",")}`);
await new Promise(() => {});
