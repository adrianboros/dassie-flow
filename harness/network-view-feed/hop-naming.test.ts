// Tests of the hop naming: node --test harness/network-view-feed/
// A packet over three nodes (payer d6, connector d5, payee d7) carries one condition on every hop.
// The three nodes' streams arrive in each of the six possible orders; each hop must be named
// with its own far node. `legacyJoin` is the feed's former rule (join the condition across nodes'
// streams), kept here to show the case it got wrong.
import { test } from "node:test";
import assert from "node:assert/strict";
import { HopNamer, BASIS_NONE, BASIS_UNKNOWN, type HopLine, type StreamPacket } from "./hop-naming.ts";

const ID = { d5: "id-of-d5", d6: "id-of-d6", d7: "id-of-d7" } as const;
const COND = "ab".repeat(32);
const iso = (ms: number | bigint | string) => new Date(Number(ms)).toISOString();

// What each node's stream reports for the one packet: the first event has no destination yet (the
// packet is not routed); the second names the peering (`peer:<n>`, the node's own number) and
// the peer's node ID.
type Ev = { node: string; p: StreamPacket; cond: string };
const first = (node: string, seq: number, src: string): Ev =>
  ({ node, cond: COND, p: { trace: { epoch: 1, sequence: seq }, source: src, destination: "", receivedAtUnixMs: 1000 } });
const routed = (node: string, seq: number, src: string, dest: string, destNode: string, t: number): Ev =>
  ({ node, cond: COND, p: { trace: { epoch: 1, sequence: seq }, source: src, destination: dest, destinationNode: destNode, receivedAtUnixMs: t } });
const streams: Record<string, Ev[]> = {
  d6: [first("d6", 1, "local:0"), routed("d6", 1, "local:0", "peer:1", ID.d5, 1001)],
  d5: [first("d5", 7, "peer:4"), routed("d5", 7, "peer:4", "peer:2", ID.d7, 1002)],
  d7: [first("d7", 3, "peer:9")],
};
const perms = <T,>(a: T[]): T[][] => a.length < 2 ? [a] : a.flatMap((x, i) => perms([...a.slice(0, i), ...a.slice(i + 1)]).map((r) => [x, ...r]));
const orders = perms(["d5", "d6", "d7"]);
const expected = ["d5>d7", "d6>d5"];

function run(order: string[]): string[] {
  const lines: HopLine[] = [];
  const n = new HopNamer((l) => lines.push(l), iso);
  for (const [node, id] of Object.entries(ID)) n.setNodeId(node, id);
  for (const node of order) for (const e of streams[node]) n.onPacket(e.node, e.p);
  return lines.map((l) => `${l.from}>${l.to}`).sort();
}

// The former rule, as it was in feed.ts: peering -> the node that reported the same condition.
function legacyJoin(order: string[]): string[] {
  const peerNode = new Map<string, string>(), pendingOut = new Map<string, { node: string; n: string }>(), pendingIn = new Map<string, string>();
  const hops: string[] = [];
  const learn = (node: string, n: string, far: string) => { if (!peerNode.has(`${node}:${n}`)) { peerNode.set(`${node}:${n}`, far); hops.push(`${node}>${far}`); } };
  for (const node of order) for (const { p, cond } of streams[node]) {
    if (p.source.startsWith("peer:")) {
      const tx = pendingOut.get(cond);
      if (tx && tx.node !== node) { pendingOut.delete(cond); learn(tx.node, tx.n, node); } else pendingIn.set(cond, node);
    }
    if (p.destination.startsWith("peer:")) {
      const rx = pendingIn.get(cond);
      if (rx && rx !== node) { pendingIn.delete(cond); learn(node, p.destination.slice(5), rx); } else pendingOut.set(cond, { node, n: p.destination.slice(5) });
    }
  }
  return hops.sort();
}

test("every order of the streams gives each hop its own far node", () => {
  for (const o of orders) assert.deepEqual(run(o), expected, `order ${o}`);
});

test("the former join misnames a hop in some order (why it was replaced)", () => {
  const wrong = orders.filter((o) => JSON.stringify(legacyJoin(o)) !== JSON.stringify(expected));
  assert.ok(wrong.length > 0, "expected the old join to fail in at least one order");
});

test("a hop is written once, however many events the packet's record has", () => {
  const lines: HopLine[] = [];
  const n = new HopNamer((l) => lines.push(l), iso);
  n.setNodeId("d5", ID.d5);
  const e = streams.d6[1];
  n.onPacket("d6", e.p); n.onPacket("d6", e.p);
  assert.equal(lines.length, 1);
});

test("no destination node, or one that is not a demo node, is written unplaced and never guessed", () => {
  const lines: HopLine[] = [];
  const n = new HopNamer((l) => lines.push(l), iso);
  n.setNodeId("d5", ID.d5);
  n.onPacket("d6", { trace: { epoch: 1, sequence: 1 }, source: "local:0", destination: "peer:1", receivedAtUnixMs: 1 });
  n.onPacket("d6", { trace: { epoch: 1, sequence: 2 }, source: "local:0", destination: "peer:1", destinationNode: "someone-else", receivedAtUnixMs: 2 });
  assert.deepEqual(lines.map((l) => [l.to, l.basis]), [[null, BASIS_NONE], [null, BASIS_UNKNOWN]]);
});

test("a packet to a non-peer endpoint is no hop", () => {
  const lines: HopLine[] = [];
  new HopNamer((l) => lines.push(l), iso).onPacket("d5", { trace: { epoch: 1, sequence: 1 }, source: "peer:4", destination: "local:0", receivedAtUnixMs: 1 });
  assert.equal(lines.length, 0);
});
