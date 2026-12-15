// Pays from a dev node's BTP endpoint to the STREAM credentials of an incoming payment that
// someone else created (here: `receive.exs create` + `creds`, through the front door). Derived
// from ../s2-1-stream-pay/stream_pay.ts, which creates the incoming payment itself over IPC.
//   node pay_to.ts <state-dir> <from dN> <credentials.json> <amount in nano-dollars> [ledger]
// credentials.json: {"destination": "<ILP address>", "secret": "<base64url STREAM secret>"}
import { Buffer } from "node:buffer";
import { createHash } from "node:crypto";
import { readFile } from "node:fs/promises";
import WebSocket from "#ws";
import { createConnection } from "ilp-protocol-stream";
import { RpcClient } from "@dassie/rpc";
import { ipcConnector } from "@dassie/rpc/ipc";
import { BtpClient } from "./btp.ts";

const [state, from, credsFile, amount, ledger = "stub+usd"] = process.argv.slice(2);
const sock = (n: string) =>
  `${process.env.XDG_RUNTIME_DIR ?? "/tmp"}/dassie-dev-${
    createHash("sha256").update(state).digest("hex").slice(0, 12)
  }/${n}.sock`;
const rpc = (n: string) => new RpcClient({ url: "ipc", connect: ipcConnector(sock(n)) });
const a = rpc(from);
const token = await a.call("createBtpToken", { label: "s2-1", ledger });
const creds = JSON.parse(await readFile(credsFile, "utf8"));
console.log("destination", creds.destination);
const ca = await readFile(`${state}/tls/ca.pem`, "utf8");
const server = token.url.replace(/@[^:@]+:/, "@localhost:");
class TWS extends WebSocket { constructor(url: string) { super(url, { ca }); } }
const plugin = new BtpClient({ server }, { WebSocket: TWS as typeof WebSocket });
await plugin.connect();
try {
  const connection = await createConnection({
    plugin,
    destinationAccount: creds.destination,
    sharedSecret: Buffer.from(creds.secret, "base64url"),
  });
  const stream = connection.createStream();
  await stream.sendTotal(Number(amount), { timeout: 120_000 });
  console.log("sent", stream.totalSent, "of", amount, "delivered", stream.totalDelivered);
  await connection.end();
} finally {
  await plugin.disconnect();
}
a.close();
process.exit(0);
