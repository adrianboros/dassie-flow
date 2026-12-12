// A loopback-only TLS forwarder on port 443 for a dev front door's names.
//
// The demo network's front door answers its names (`<node ID>.kidgarten.localhost`) on the default
// HTTPS port only, while it listens on 127.0.0.1:<10300 + offset>. Dassie's dev proxy would map
// them, but on macOS it cannot bind 127.0.0.1:443 without privileges. This forwarder binds the
// wildcard address on 443 (which macOS allows unprivileged), takes loopback clients only, reads the
// TLS ClientHello's server name with Dassie's own `readHello` (apps/dev/src/proxy.ts), and passes a
// connection whose name ends in `.<domain>` to the front door. It never terminates TLS: bytes pass
// through unchanged. Everything else is closed.
//
// Usage (Node 26, from anywhere):
//   node forward-443.ts <dassie checkout> <front door port> [domain] [listen port]
//   node forward-443.ts ../../../dassie 34300 kidgarten.localhost
//
// It logs one line per connection, with UTC timestamps, to stdout. Stop it with Ctrl-C or SIGTERM.

import { createConnection, createServer, type Socket } from "node:net";
import { resolve } from "node:path";
import { pathToFileURL } from "node:url";

const [dassie, doorPortArg, domain = "kidgarten.localhost", listenArg = "443"] =
  process.argv.slice(2);
if (dassie === undefined || doorPortArg === undefined) {
  console.error(
    "usage: node forward-443.ts <dassie checkout> <front door port> [domain] [listen port]",
  );
  process.exit(2);
}
const doorPort = Number(doorPortArg);
const listenPort = Number(listenArg);

const proxy = (await import(
  pathToFileURL(resolve(dassie, "apps/dev/src/proxy.ts")).href
)) as {
  readHello(
    socket: Socket,
  ): Promise<{ bytes: Uint8Array; name?: string } | undefined>;
};

const log = (line: string) => console.log(`${new Date().toISOString()} ${line}`);
const loopback = (address: string | undefined) =>
  address === "127.0.0.1" || address === "::1" || address === "::ffff:127.0.0.1";
const suffix = `.${domain}`;

const server = createServer({ allowHalfOpen: true }, async (socket) => {
  const from = `${socket.remoteAddress}:${socket.remotePort}`;
  socket.on("error", () => {});
  if (!loopback(socket.remoteAddress)) {
    log(`refuse from=${from} (not loopback)`);
    socket.destroy();
    return;
  }
  const hello = await proxy.readHello(socket);
  const name = hello?.name?.toLowerCase();
  if (hello === undefined || name === undefined || !name.endsWith(suffix)) {
    log(`drop sni=${name ?? "-"} from=${from}`);
    socket.destroy();
    return;
  }
  log(`pass sni=${name} from=${from}`);
  const upstream = createConnection({ host: "127.0.0.1", port: doorPort, allowHalfOpen: true });
  upstream.on("error", () => socket.destroy());
  upstream.once("close", () => socket.destroy());
  socket.once("close", () => upstream.destroy());
  upstream.write(hello.bytes);
  socket.pipe(upstream);
  upstream.pipe(socket);
  socket.resume();
});

server.on("error", (error: NodeJS.ErrnoException) => {
  log(`cannot listen on ${listenPort}: ${error.code ?? error.message}`);
  process.exit(1);
});
server.listen({ port: listenPort, host: "::" }, () => {
  log(`forwarder on ${listenPort} -> 127.0.0.1:${doorPort} for *${suffix}, loopback clients only`);
});

for (const signal of ["SIGINT", "SIGTERM"] as const) {
  process.on(signal, () => {
    log("stopping");
    server.close();
    process.exit(0);
  });
}
