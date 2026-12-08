// Starts Dassie's `periphery` scenario with a front door, as the front door end-to-end test does
// (Dassie tests/e2e/front_door_test.ts, step 1), and prints what the front door and the periphery
// node log, and what a client gets by asking the front door for the node's name. It is not part
// of Dassie and changes nothing in it. Run per README.md.
import { readFile } from "node:fs/promises";
import { rootCertificates } from "node:tls";
import { Agent, buildConnector, setGlobalDispatcher } from "undici";
import { Scenario } from "@dassie/dev/scenario";

const DASSIE = process.env.DASSIE_BIN!; // dassie/target/e2e/dassie
const DOMAIN = "front-door.test";
const PORT = 18870; // the test's front door port
const OFFSET = 14_600; // the test's port offset

const lines: string[] = [];
const scenario = await Scenario.temporary("periphery", {
  dassie: DASSIE,
  portOffset: OFFSET,
  frontDoor: { domain: DOMAIN, port: PORT },
  onLine: (node, _stream, line) => {
    lines.push(`[${node}] ${line}`);
  },
});
try {
  const ca = await readFile(scenario.caFile, "utf8");
  const connect = buildConnector({ ca: [...rootCertificates, ca] });
  setGlobalDispatcher(
    new Agent({
      connect(options, callback) {
        const door = options.hostname.endsWith(`.${DOMAIN}`);
        connect({
          ...options,
          hostname: door ? "127.0.0.1" : options.hostname,
          port: door ? `${PORT}` : options.port,
          servername: options.hostname,
        }, callback);
      },
    }),
  );
  const [core, periphery] = scenario.nodes;
  const name = scenario.frontDoor!.name(periphery.id);
  console.log(`core node ID:       ${core.id}`);
  console.log(`periphery node ID:  ${periphery.id}`);
  console.log(`front door entry:   ${scenario.frontDoor!.entry}`);
  console.log(`name through door:  ${name}`);
  await scenario.until("the front door reaches the node", async () => {
    const reply = await fetch(`https://${name}/.well-known/pay`).catch(
      () => undefined,
    );
    return reply?.status === 200;
  });
  const reply = await fetch(`https://${name}/.well-known/pay`);
  console.log(`GET https://${name}/.well-known/pay -> ${reply.status}`);
  console.log(await reply.text());
  const wrong = await fetch(
    `https://nosuchnode.${DOMAIN}/.well-known/pay`,
  ).catch((e) => ({ status: `error ${e}`, text: async () => "" }));
  console.log(`GET https://nosuchnode.${DOMAIN}/.well-known/pay -> ${wrong.status}`);
  await new Promise((r) => setTimeout(r, 2000));
} finally {
  await scenario.stop();
  console.log("---- log lines (front door and periphery node; others omitted)");
  for (const l of lines) {
    if (l.startsWith("[front-door]") || l.includes("relay") || l.includes(DOMAIN)) {
      console.log(l);
    }
  }
}
