// grants.ts <state> <dN>: the node's pending and approved grants (first message of each subscription), as JSON
import { createHash } from "node:crypto";
import { RpcClient } from "@dassie/rpc";
import { ipcConnector } from "@dassie/rpc/ipc";
const [state, node] = process.argv.slice(2);
const dir = `${process.env.XDG_RUNTIME_DIR ?? "/tmp"}/dassie-dev-${createHash("sha256").update(state).digest("hex").slice(0, 12)}`;
const j = (v: unknown) => JSON.stringify(v, (k, x) => (k === "$typeName" ? undefined : typeof x === "bigint" ? x.toString() : x));
for (const m of ["subscribePendingGrants", "subscribeGrants"]) {
  const c = new RpcClient({ url: "ipc", connect: ipcConnector(`${dir}/${node}.sock`) });
  await Promise.race([
    new Promise<void>((res) => { c.stream(m, {} as never, (ev: any) => { console.log(`${m} ${j(ev)}`); res(); }).catch((e: Error) => { console.log(`${m} ERROR ${e.message}`); res(); }); }),
    new Promise<void>((res) => setTimeout(() => { console.log(`${m} (no message in 5 s)`); res(); }, 5000)),
  ]);
  c.close();
}
process.exit();
