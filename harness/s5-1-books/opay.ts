// Quotes and pays as a dev node's owner (QuoteSend, SendPayment), then polls the
// outgoing payment until it ends. Prints the quote, the final payment and the times.
// Usage: node opay.ts <state-dir> <dN> <recipient> <ledger> <receive amount> [note]
import { createHash } from "node:crypto";
import { RpcClient } from "@dassie/rpc";
import { ipcConnector } from "@dassie/rpc/ipc";
const [state, node, recipient, ledger, amount, note = ""] = process.argv.slice(2);
const dir = `${process.env.XDG_RUNTIME_DIR ?? "/tmp"}/dassie-dev-${createHash("sha256").update(state).digest("hex").slice(0, 12)}`;
const c = new RpcClient({ url: "ipc", connect: ipcConnector(`${dir}/${node}.sock`) });
const j = (v: unknown) => JSON.stringify(v, (k, x) => (k === "$typeName" ? undefined : typeof x === "bigint" ? x.toString() : x));
const t0 = Date.now();
try {
  const { quote } = await c.call("quoteSend", { recipient, ledger, amount: { case: "receiveAmount", value: BigInt(amount) }, note }) as any;
  console.log(`quote at ${t0} ${j(quote)}`);
  const { payment } = await c.call("sendPayment", { quoteId: quote.id }) as any;
  console.log(`sent at ${Date.now()} ${j(payment)}`);
  for (let i = 0; i < 240; i++) {
    await new Promise((r) => setTimeout(r, 1000));
    const { payments } = await c.call("listOutgoingPayments", {}) as any;
    const p = payments.find((x: any) => x.id === payment.id);
    if (p && !["pending", "sending", "funding", "open"].includes(p.state)) { console.log(`ended at ${Date.now()} (${Date.now() - t0} ms) ${j(p)}`); break; }
    if (i % 10 === 9) console.log(`  ${i + 1}s: ${p?.state} sent ${p?.sentAmount}`);
  }
} catch (e) { console.log(`ERROR at ${Date.now()}: ${(e as Error).message}`); process.exitCode = 1; }
c.close();
process.exit();
