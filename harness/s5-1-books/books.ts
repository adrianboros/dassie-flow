// Prints a dev node's books (non-zero accounts, net = credits - debits), hub accounts and peer settings.
// Usage: node books.ts <state-dir> <dN> [path filter regex]
import { createHash } from "node:crypto";
import { RpcClient } from "@dassie/rpc";
import { ipcConnector } from "@dassie/rpc/ipc";
const [state, node, filter = ""] = process.argv.slice(2);
const dir = `${process.env.XDG_RUNTIME_DIR ?? "/tmp"}/dassie-dev-${createHash("sha256").update(state).digest("hex").slice(0, 12)}`;
const c = new RpcClient({ url: "ipc", connect: ipcConnector(`${dir}/${node}.sock`) });
const re = new RegExp(filter);
const { accounts } = await c.call("listAccounts", {});
console.log(`== ${node} accounts (credits-debits posted; pending d/c)`);
for (const a of accounts) {
  if (!re.test(a.path)) continue;
  if (a.debitsPosted === 0n && a.creditsPosted === 0n && a.debitsPending === 0n && a.creditsPending === 0n) continue;
  const pend = a.debitsPending || a.creditsPending ? `  pending d${a.debitsPending}/c${a.creditsPending}` : "";
  console.log(`  ${a.path.padEnd(64)} net ${(a.creditsPosted - a.debitsPosted).toString().padStart(16)}  (d ${a.debitsPosted} c ${a.creditsPosted})${pend}`);
}
try {
  const { hubs } = await c.call("getHubStatus", {});
  for (const h of hubs as any[]) {
    const holds = (l: any[]) => l.map((x) => `${x.node ?? x.peer ?? "?"}:${x.amount ?? JSON.stringify(x, (_k, v) => typeof v === "bigint" ? v.toString() : v)}`).join(",");
    console.log(`== ${node} hub ${h.scheme} acct ${h.account} conn ${h.connection} balance ${h.balance} reserve ${h.reserve} floor ${h.floor} ceiling ${h.ceiling} deposited ${h.deposited} withdrawn ${h.withdrawn} automatic ${h.automatic} paying [${holds(h.paying)}] taking [${holds(h.taking)}]`);
  }
} catch (e) { console.log(`  (no hub status: ${(e as Error).message})`); }
try {
  const { settings } = await c.call("getPeerSettings", {}) as any;
  console.log(`== ${node} peer settings fee ${settings.connectorFeePpm} ppm, spread ${settings.fxSpreadPpm} ppm, k ${settings.rebalancePpm} ppm, offerSwaps ${settings.offerSwaps}, swapping ${settings.swapping}`);
} catch (e) { console.log(`  (no peer settings: ${(e as Error).message})`); }
c.close();
process.exit();
