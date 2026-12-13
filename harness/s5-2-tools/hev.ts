// Prints a hub event log (hubevents.ts output) one event per line, leaving out lag, block and
// account events (account events with -a) and commitments and claims (shown with -c).
// Usage: node hev.ts <hub-events.jsonl> [-a] [-c]
import { readFileSync } from "node:fs";

const [file, ...flags] = process.argv.slice(2);
for (const line of readFileSync(file, "utf8").split("\n")) {
  if (!line) continue;
  const r = JSON.parse(line);
  const at = String(r.at).slice(11, 23);
  const ev = r.ev;
  if (!ev) {
    console.log(at, r.node, "ERR", r.error);
    continue;
  }
  const k = ev.event?.case;
  const v = ev.event?.value ?? {};
  if (k === "lagged" || k === "block" || k === "account") {
    if (k === "account" && flags.includes("-a")) {
      const keep = Object.fromEntries(["height", "balance", "deposited", "withdrawn", "returned"].map((x) => [x, v[x]]));
      console.log(at, r.node, "account", keep);
    }
    continue;
  }
  if ((k === "commitment" || k === "claim") && !flags.includes("-c")) continue;
  const shown = Object.fromEntries(Object.entries(v).filter(([x]) => x !== "$typeName"));
  console.log(at, r.node, String(ev.scheme ?? "").replace("hub-xrpl-testnet-", ""), k, JSON.stringify(shown).slice(0, 230));
}
