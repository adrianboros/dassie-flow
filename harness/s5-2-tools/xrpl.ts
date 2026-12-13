// Fake XRP Ledger transactions by account, over its websocket.
// Usage: node xrpl.ts <ws url> <account[,account...]> [ledger_min]    -> JSON lines, oldest first
//        FOLLOW=1 node xrpl.ts <ws url> <account> [ledger_min]         -> also follows every account those transactions name
// (An earlier comment here offered "--all"; there is no such option: S5.4 gate.)
const [url, account, min = "1"] = process.argv.slice(2);
const ws = new WebSocket(url);
let id = 0; const pend = new Map<number, (r: any) => void>();
ws.onmessage = (m) => { const r = JSON.parse(String(m.data)); pend.get(r.id)?.(r); pend.delete(r.id); };
const call = (command: string, extra: object = {}) => new Promise<any>((res) => { const i = ++id; pend.set(i, res); ws.send(JSON.stringify({ id: i, command, ...extra })); });
await new Promise((r) => (ws.onopen = r));
async function txs(acct: string) {
  const out: any[] = []; let marker: unknown;
  do {
    const r = await call("account_tx", { account: acct, ledger_index_min: Number(min), ledger_index_max: -1, limit: 400, forward: true, ...(marker ? { marker } : {}) });
    if (r.status === "error") { console.error(acct, JSON.stringify(r).slice(0, 200)); break; }
    out.push(...r.result.transactions); marker = r.result.marker;
  } while (marker);
  return out;
}
const seen = new Map<string, any>();
const follow = process.env.FOLLOW === "1";
const queue = account.split(",");
const done = new Set<string>();
while (queue.length) {
  const a = queue.shift()!; if (done.has(a)) continue; done.add(a);
  for (const t of await txs(a)) {
    const h = t.tx.hash ?? JSON.stringify(t.tx);
    if (!seen.has(h)) seen.set(h, t);
    if (follow) for (const k of ["Account", "Destination"]) if (t.tx[k] && !done.has(t.tx[k])) queue.push(t.tx[k]);
  }
}
const rows = [...seen.values()].sort((x, y) => x.tx.ledger_index - y.tx.ledger_index || (x.meta?.TransactionIndex ?? 0) - (y.meta?.TransactionIndex ?? 0));
for (const t of rows) console.log(JSON.stringify({ ledger: t.tx.ledger_index, date: t.tx.date, type: t.tx.TransactionType, account: t.tx.Account, destination: t.tx.Destination, amount: t.tx.Amount, fee: t.tx.Fee, result: t.meta?.TransactionResult, hash: t.tx.hash?.slice(0, 12), memos: t.tx.Memos ? t.tx.Memos.length : undefined }));
process.exit();
