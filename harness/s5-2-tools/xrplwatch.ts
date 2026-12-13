// Records every XRP Ledger transaction of the given accounts as it closes, plus a line per
// closed ledger with its time (subscribe to ledger and accounts). Usage: node xrplwatch.ts <ws> <out> <acct,acct,...>
import { appendFileSync } from "node:fs";
const [url, out, accts] = process.argv.slice(2);
const ws = new WebSocket(url);
ws.onmessage = (m) => { const r = JSON.parse(String(m.data)); appendFileSync(out, JSON.stringify({ at: new Date().toISOString(), msg: r }) + "\n"); };
await new Promise((r) => (ws.onopen = r));
ws.send(JSON.stringify({ id: 1, command: "subscribe", streams: ["ledger"], accounts: accts.split(",") }));
await new Promise(() => {});
