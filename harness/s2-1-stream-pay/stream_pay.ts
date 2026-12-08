// Pays from a dev node's BTP endpoint to another node's STREAM credentials, as
// tests/e2e/scenarios_test.ts `pay` does. Usage:
//   node stream_pay.ts <state-dir> <from dN> <to dN> <amount in nano-dollars> [ledger] [receive ledger]
// [receive ledger]: the payee's ledger to create the incoming payment on; its default wallet
// address's if left out.
import { Buffer } from "node:buffer";
import { createHash } from "node:crypto";
import { readFile } from "node:fs/promises";
import WebSocket from "#ws";
import { createConnection } from "ilp-protocol-stream";
import { RpcClient } from "@dassie/rpc";
import { ipcConnector } from "@dassie/rpc/ipc";
import { BtpClient } from "./btp.ts";

const [state, from, to, amount, ledger = "stub+usd", receiveLedger = ""] = process.argv.slice(2);
const sock = (n: string) =>
  `${process.env.XDG_RUNTIME_DIR ?? "/tmp"}/dassie-dev-${
    createHash("sha256").update(state).digest("hex").slice(0, 12)
  }/${n}.sock`;
const rpc = (n: string) => new RpcClient({ url: "ipc", connect: ipcConnector(sock(n)) });
const a = rpc(from), b = rpc(to);
const token = await a.call("createBtpToken", { label: "s2-1", ledger });
const { payment } = await b.call("createIncomingPayment", { ledger: receiveLedger });
if (!payment) throw new Error("no credentials");
console.log("destination", payment.destinationAccount, "ledger", payment.ledger, payment.assetCode);
const ca = await readFile(`${state}/tls/ca.pem`, "utf8");
const server = token.url.replace(/@[^:@]+:/, "@localhost:");
class TWS extends WebSocket { constructor(url: string) { super(url, { ca }); } }
const plugin = new BtpClient({ server }, { WebSocket: TWS as typeof WebSocket });
await plugin.connect();
try {
  const connection = await createConnection({
    plugin,
    destinationAccount: payment.destinationAccount,
    sharedSecret: Buffer.from(payment.sharedSecret),
  });
  const stream = connection.createStream();
  await stream.sendTotal(Number(amount), { timeout: 120_000 });
  console.log("sent", stream.totalSent, "of", amount, "delivered", stream.totalDelivered);
  await connection.end();
} finally {
  await plugin.disconnect();
}
const { payments } = await b.call("listIncomingPayments", { limit: 10 });
const got = payments.find((p) => p.id === payment.id);
console.log("incoming payment", got?.ledger, "received", got?.receivedAmount, got?.assetCode, "scale", got?.assetScale);
a.close(); b.close();
process.exit(0);
