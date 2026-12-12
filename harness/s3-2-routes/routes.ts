// Joins the packet traces of a dev network's nodes by each Prepare's execution
// condition (the same on every hop) and prints the route the fulfilled
// packets took, hop by hop, with the ledgers they came in and went out on.
// Usage: node routes.ts <state-dir> <since unix ms> [until unix ms]
import { createHash } from "node:crypto";
import { RpcClient } from "@dassie/rpc";
import { ipcConnector } from "@dassie/rpc/ipc";

// Node IDs of the kidgarten-demo slots (fixed by Dassie's dev vanity table).
const NAMES: Record<string, string> = {
  "4lhg2yuwje6ai2ly6suw42foizfxpkbrigaowiy": "d1", "flk53ojegpu3gomxs7iuakthij45fwlowlswjcy": "d2",
  "2qxsr6l3n4amomoghf3fvv5tlxp3fuid5xeyjby": "d3", "tq3yod5kmtjrjm7fhvmaxax2iusvzswescizfkq": "d4",
  "5pn3dttbieq2rzacyytbyw5wjvapmli7bq3elfa": "d5", "eudgrduecmzhgkttqlivgnvsswtdkiyjsmhx3by": "d6",
  "2wubso2ncw5at2mf5ps73sbz5mqhri2ho3phm3y": "d7", "w6rppvwe3kugbrfl5elr4slxxev2jwktcr7dgxq": "d8",
  "zlaagg2u2mhmngotmg6z5ojl7c2mkxzcxu7to2a": "d9", "uq3bwexkvghmmwsvwi5rc72cdf62hw3zczt5fmi": "d10",
};
const STATES = ["?", "pending", "fulfilled", "rejected"];
const [state, since = "0", until = "9999999999999"] = process.argv.slice(2);
const dir = `${process.env.XDG_RUNTIME_DIR ?? "/tmp"}/dassie-dev-${createHash("sha256").update(state).digest("hex").slice(0, 12)}`;
type Hop = { node: string; from: string; to: string; lin: string; lout: string; ain: bigint; aout: bigint; st: string; code: string; at: number };
const byCondition = new Map<string, Hop[]>();
for (let i = 1; i <= 10; i++) {
  const n = `d${i}`;
  const c = new RpcClient({ url: "ipc", connect: ipcConnector(`${dir}/${n}.sock`) });
  // The trace lists oldest first, at most 1000 a call: page to the end.
  const packets = [];
  for (let after: { epoch: bigint; sequence: bigint } | undefined; ;) {
    const page = (await c.call("listPackets", { limit: 1000, after })).packets;
    packets.push(...page);
    if (page.length < 1000) break;
    after = page[page.length - 1].trace;
  }
  c.close();
  for (const p of packets) {
    const at = Number(p.receivedAtUnixMs);
    if (at < Number(since) || at > Number(until) || p.condition.length === 0) continue;
    const key = Buffer.from(p.condition).toString("hex");
    const hop: Hop = {
      node: n, at,
      from: p.sourceNode ? NAMES[p.sourceNode] ?? p.sourceNode : p.source,
      to: p.destinationNode ? NAMES[p.destinationNode] ?? p.destinationNode : p.destination || "-",
      lin: p.ledgerIn, lout: p.ledgerOut, ain: p.amountIn, aout: p.amountOut,
      st: STATES[p.state] ?? String(p.state), code: p.rejectCode,
    };
    byCondition.set(key, [...(byCondition.get(key) ?? []), hop]);
  }
}
const chains = new Map<string, { n: number; ain: bigint; aout: bigint; example: Hop[] }>();
for (const hops of byCondition.values()) {
  // Order the hops along the path: start at the one that came from no peer
  // of the network (the payer's BTP endpoint), then follow each hop's peer.
  const ordered: Hop[] = [];
  let next = hops.find((h) => !Object.values(NAMES).includes(h.from)) ?? hops[0];
  while (next && !ordered.includes(next)) {
    ordered.push(next);
    const here = next;
    next = hops.find((h) => h.node === here.to && h.from === here.node)!;
  }
  for (const h of hops) if (!ordered.includes(h)) ordered.push(h);
  hops.splice(0, hops.length, ...ordered);
  const last = hops[hops.length - 1];
  const outcome = hops.every((h) => h.st === "fulfilled") ? "fulfilled" : `${last.st}${last.code ? " " + last.code : ""} at ${last.node}`;
  const chain = hops.map((h) => `${h.node}[${h.from} ${h.lin} -> ${h.to} ${h.lout}]`).join("  ") + `  => ${outcome}`;
  const entry = chains.get(chain) ?? { n: 0, ain: 0n, aout: 0n, example: hops };
  entry.n++; entry.ain += hops[0].ain; entry.aout += last.aout;
  chains.set(chain, entry);
}
for (const [chain, e] of chains) {
  console.log(`${e.n} packets  first-hop in ${e.ain}  last-hop out ${e.aout}\n  ${chain}`);
  console.log("  example amounts: " + e.example.map((h) => `${h.node} ${h.ain}->${h.aout}`).join(", "));
}
process.exit(0);
