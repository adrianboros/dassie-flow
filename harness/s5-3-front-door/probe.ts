/**
 * Probes a dev front door: resolves wallet addresses under its domain, checks
 * each answer's node signature with `verify.ts`, and records what the front
 * door answers on its own. One JSON line per probe on stdout.
 *
 * No resolver knows the dev front door's domain, so every name under it is
 * sent to 127.0.0.1:<port>, keeping the name for TLS (SNI) and `Host`, as
 * Dassie's own end-to-end test does (`tests/e2e/front_door_test.ts`).
 *
 *   node probe.ts <ca.pem> <port> <domain> <plan.json>
 *
 * plan.json: [{ "label": "...", "host": "<id or name>", "path": "/pay/xrp",
 *   "method": "GET", "nonce": true, "expect": "<node ID>" | null }]
 * `host` without a dot is put under <domain>. `expect` overrides the node the
 * signature must come from (default: the host's first label).
 */

import { randomBytes } from "node:crypto";
import { readFileSync } from "node:fs";
import { request as httpsRequest } from "node:https";
import { checkNodeResponse } from "./verify.ts";

export interface Probe {
  label: string;
  host: string;
  path: string;
  method?: string;
  nonce?: boolean | string;
  expect?: string;
  body?: unknown;
  headers?: Record<string, string>;
  /** TLS server name, when it should differ from `host` (default: `host`). */
  sni?: string;
}

export interface Fetched {
  status: number;
  headers: Record<string, string>;
  body: Buffer;
}

export function fetchVia(
  ca: Buffer,
  port: number,
  host: string,
  path: string,
  method: string,
  headers: Record<string, string>,
  body?: string,
  sni: string = host,
): Promise<Fetched> {
  return new Promise((resolve, reject) => {
    const req = httpsRequest(
      {
        host: "127.0.0.1",
        port,
        servername: sni,
        ca,
        method,
        path,
        headers: { host, ...headers, ...(body ? { "content-length": Buffer.byteLength(body) } : {}) },
      },
      (res) => {
        const chunks: Buffer[] = [];
        res.on("data", (c) => chunks.push(c));
        res.on("end", () => {
          const h: Record<string, string> = {};
          for (const [k, v] of Object.entries(res.headers)) h[k] = Array.isArray(v) ? v.join(", ") : String(v);
          resolve({ status: res.statusCode ?? 0, headers: h, body: Buffer.concat(chunks) });
        });
      },
    );
    req.on("error", reject);
    if (body) req.write(body);
    req.end();
  });
}

const KEPT = [
  "content-type",
  "content-security-policy",
  "signature-input",
  "content-digest",
  "cache-control",
  "access-control-allow-origin",
  "x-content-type-options",
  "www-authenticate",
  "set-cookie",
  "location",
];

async function main() {
  const [caFile, portText, domain, planFile] = process.argv.slice(2);
  const ca = readFileSync(caFile);
  const port = Number(portText);
  const plan: Probe[] = JSON.parse(readFileSync(planFile, "utf8"));
  for (const p of plan) {
    const host = p.host.includes(".") ? p.host : `${p.host}.${domain}`;
    const method = p.method ?? "GET";
    const nonce = p.nonce === true ? randomBytes(16).toString("base64url") : p.nonce || undefined;
    const headers: Record<string, string> = { accept: "application/json", ...(p.headers ?? {}) };
    if (nonce) headers["dassie-nonce"] = nonce;
    const body = p.body === undefined ? undefined : JSON.stringify(p.body);
    if (body) headers["content-type"] = "application/json";
    const at = new Date().toISOString();
    try {
      const r = await fetchVia(ca, port, host, p.path, method, headers, body, p.sni ? (p.sni.includes(".") ? p.sni : `${p.sni}.${domain}`) : host);
      const url = `https://${host}${p.path}`;
      const signed = "signature-input" in r.headers;
      const verdict = signed
        ? checkNodeResponse({ method, url, nonce }, r, { expectedNodeId: p.expect })
        : { ok: false, reason: "unsigned" };
      const text = r.body.toString("utf8");
      let json: unknown = undefined;
      try {
        json = JSON.parse(text);
      } catch {
        /* not JSON */
      }
      console.log(JSON.stringify({
        at,
        label: p.label,
        request: { method, url, nonce: nonce ? "<sent>" : undefined, viaPort: port },
        status: r.status,
        headers: Object.fromEntries(KEPT.filter((k) => k in r.headers).map((k) => [k, r.headers[k]])),
        body: json ?? (text.length > 400 ? `${text.slice(0, 400)}… (${text.length} bytes)` : text),
        verdict,
      }));
    } catch (error) {
      console.log(JSON.stringify({ at, label: p.label, request: { method, host, path: p.path }, error: String(error) }));
    }
  }
}

if (import.meta.main) await main();
