import { createHash } from "node:crypto";
import { RpcClient } from "@dassie/rpc";
import { ipcConnector } from "@dassie/rpc/ipc";
const [state, ...nodes] = process.argv.slice(2);
const dir = `${process.env.XDG_RUNTIME_DIR ?? "/tmp"}/dassie-dev-${createHash("sha256").update(state).digest("hex").slice(0, 12)}`;
for (const n of nodes) {
  const c = new RpcClient({ url: "ipc", connect: ipcConnector(`${dir}/${n}.sock`) });
  const { foundings } = await c.call("listHubFoundings", {});
  console.log(n, foundings.length, "foundings:", foundings.map((f) => `stage=${f.stage} terms=${f.terms ?? ""}`).join(" | "));
  c.close();
}
process.exit(0);
