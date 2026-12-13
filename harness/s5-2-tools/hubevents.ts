// Records each node's hub events (subscribeHubEvents) as JSON lines with the local receive time.
// Usage: node hubevents.ts <state-dir> <out file> <dN> [<dN> ...]
import { createHash } from "node:crypto";
import { appendFileSync } from "node:fs";
import { RpcClient } from "@dassie/rpc";
import { ipcConnector } from "@dassie/rpc/ipc";
const [state, out, ...nodes] = process.argv.slice(2);
const dir = `${process.env.XDG_RUNTIME_DIR ?? "/tmp"}/dassie-dev-${createHash("sha256").update(state).digest("hex").slice(0, 12)}`;
const j = (v: unknown) => JSON.stringify(v, (k, x) => (k === "$typeName" ? undefined : typeof x === "bigint" ? x.toString() : x instanceof Uint8Array ? Buffer.from(x).toString("hex") : x));
for (const node of nodes) {
  (async () => {
    for (;;) {
      const c = new RpcClient({ url: "ipc", connect: ipcConnector(`${dir}/${node}.sock`) });
      try {
        await c.stream("subscribeHubEvents", {} as never, (ev: any) => {
          appendFileSync(out, j({ node, at: new Date().toISOString(), ev }) + "\n");
        }, { idleTimeoutMs: 3_600_000 });
      } catch (e) { appendFileSync(out, j({ node, at: new Date().toISOString(), error: (e as Error).message }) + "\n"); }
      c.close(); await new Promise((r) => setTimeout(r, 2000));
    }
  })();
}
