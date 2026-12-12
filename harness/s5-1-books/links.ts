// Per link (node, incoming side -> outgoing side, ledgers): packets, largest fulfilled amount in and out,
// reject codes, and the most money in flight at once (sum of amountOut of packets pending at the same
// time, by receivedAt..resolvedAt). Reads every node's whole packet trace.
// Usage: node links.ts <state-dir> [since unix ms] [until unix ms]
import { createHash } from "node:crypto";
import { RpcClient } from "@dassie/rpc";
import { ipcConnector } from "@dassie/rpc/ipc";
const NAMES: Record<string, string> = {
  "5pn3dttbieq2rzacyytbyw5wjvapmli7bq3elfa": "d5", "eudgrduecmzhgkttqlivgnvsswtdkiyjsmhx3by": "d6",
  "2wubso2ncw5at2mf5ps73sbz5mqhri2ho3phm3y": "d7", "w6rppvwe3kugbrfl5elr4slxxev2jwktcr7dgxq": "d8",
  "zlaagg2u2mhmngotmg6z5ojl7c2mkxzcxu7to2a": "d9", "uq3bwexkvghmmwsvwi5rc72cdf62hw3zczt5fmi": "d10",
};
const [state, since = "0", until = "9999999999999"] = process.argv.slice(2);
const dir = `${process.env.XDG_RUNTIME_DIR ?? "/tmp"}/dassie-dev-${createHash("sha256").update(state).digest("hex").slice(0, 12)}`;
for (const n of ["d5", "d6", "d7", "d8", "d9", "d10"]) {
  const c = new RpcClient({ url: "ipc", connect: ipcConnector(`${dir}/${n}.sock`) });
  const all: any[] = [];
  for (let after: any; ;) {
    const page = (await c.call("listPackets", { limit: 1000, after })).packets;
    all.push(...page);
    if (page.length < 1000) break;
    after = page[page.length - 1].trace;
  }
  c.close();
  const links = new Map<string, any[]>();
  for (const p of all) {
    const at = Number(p.receivedAtUnixMs);
    if (at < Number(since) || at > Number(until)) continue;
    const from = p.sourceNode ? NAMES[p.sourceNode] ?? p.sourceNode : p.source;
    const to = p.destinationNode ? NAMES[p.destinationNode] ?? p.destinationNode : p.destination || "-";
    const key = `${n}: ${from} ${p.ledgerIn} -> ${to} ${p.ledgerOut || "-"}`;
    links.set(key, [...(links.get(key) ?? []), p]);
  }
  for (const [key, ps] of [...links].sort()) {
    const ok = ps.filter((p) => p.state === 2 && p.amountIn > 0n);
    const codes: Record<string, number> = {};
    for (const p of ps) if (p.rejectCode) codes[p.rejectCode] = (codes[p.rejectCode] ?? 0) + 1;
    const maxIn = ok.reduce((m, p) => (p.amountIn > m ? p.amountIn : m), 0n);
    const maxOut = ok.reduce((m, p) => (p.amountOut > m ? p.amountOut : m), 0n);
    // money in flight: forwarded packets (amountOut > 0), pending between receive and resolve
    const ev: [number, bigint][] = [];
    for (const p of ps) if (p.amountOut > 0n && p.resolvedAtUnixMs > p.receivedAtUnixMs && p.destination !== "") {
      ev.push([Number(p.receivedAtUnixMs), p.amountOut], [Number(p.resolvedAtUnixMs) + 0.5, -p.amountOut]);
    }
    ev.sort((a, b) => a[0] - b[0]);
    let cur = 0n, peak = 0n;
    for (const [, d] of ev) { cur += d; if (cur > peak) peak = cur; }
    console.log(`${key}\n    packets ${ps.length}, fulfilled with money ${ok.length}, largest fulfilled in ${maxIn} out ${maxOut}, peak in flight out ${peak}, rejects ${JSON.stringify(codes)}`);
  }
}
process.exit();
