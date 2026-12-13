// Summarises the harness's Open Payments call record (JSON lines) to one line per call: time,
// label, method, a shortened URL, status, and the amounts or state the answer carried.
// Usage: node summ.ts <calls.jsonl>
import { readFileSync } from "node:fs";

const value = (a: any) => a?.value;
for (const line of readFileSync(process.argv[2], "utf8").split("\n")) {
  if (!line) continue;
  const r = JSON.parse(line);
  const resp = r.response && typeof r.response === "object" ? r.response : {};
  const status = resp.status ?? null;
  const b = resp.body;
  const url = String(r.url ?? "")
    .replace(/https:\/\/(d\d+)\.localhost:\d+/g, "$1")
    .replace(/https:\/\/([a-z0-9]{8})[a-z0-9]*\.kidgarten\.localhost/g, "$1…kg")
    .replace(/([0-9a-f]{8})-[0-9a-f-]{27}/g, "$1…");
  let extra = "";
  if (b && typeof b === "object" && !Array.isArray(b)) {
    if ("receivedAmount" in b) {
      extra = `received=${value(b.receivedAmount)} of ${value(b.incomingAmount)} completed=${b.completed} methods=${(b.methods ?? []).length}`;
    } else if ("debitAmount" in b) extra = `debit=${value(b.debitAmount)} receive=${value(b.receiveAmount)}`;
    else if ("state" in b) extra = `state=${b.state}`;
    else if ("error" in b) extra = `error=${JSON.stringify(b.error).slice(0, 100)}`;
  }
  const at = String(r.at).slice(11, 23);
  console.log(`${at} ${String(r.label).padEnd(28)} ${String(r.method ?? "").padEnd(5)} ${url.slice(0, 70).padEnd(70)} ${status} ${extra}`);
}
