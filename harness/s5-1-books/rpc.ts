// Calls one owner RPC method of a dev node and prints the answer as JSON.
// Usage: node rpc.ts <state-dir> <dN> <method> ['<json request>']  (write uint64 as "123n")
import { createHash } from "node:crypto";
import { RpcClient } from "@dassie/rpc";
import { ipcConnector } from "@dassie/rpc/ipc";
const [state, node, method, body = "{}"] = process.argv.slice(2);
const dir = `${process.env.XDG_RUNTIME_DIR ?? "/tmp"}/dassie-dev-${createHash("sha256").update(state).digest("hex").slice(0, 12)}`;
const req = JSON.parse(body, (_k, v) => (typeof v === "string" && /^\d+n$/.test(v) ? BigInt(v.slice(0, -1)) : v));
const c = new RpcClient({ url: "ipc", connect: ipcConnector(`${dir}/${node}.sock`) });
try {
  const res = await c.call(method as never, req as never);
  console.log(JSON.stringify(res, (_k, v) => (typeof v === "bigint" ? v.toString() : v instanceof Uint8Array ? Buffer.from(v).toString("hex") : v), 2));
} catch (e) { console.log(`ERROR ${method}: ${(e as Error).message}`); process.exitCode = 1; }
c.close();
process.exit();
