/**
 * An independent check of a Dassie node's signed Open Payments answer, as a
 * Dassie-aware client makes it.
 *
 * Written from Dassie's spec (`spec/areas/payments.md#signed-responses`,
 * `spec/areas/identity.md#node-id`) and read against its code
 * (`crates/dassie-payments/src/httpsig.rs` `check_node_response`,
 * `crates/dassie-identity/src/node_id.rs` `hash_input`) at Dassie `610efe75`.
 * It shares no code with Dassie: Node's own `crypto` only.
 *
 * What it checks, in order:
 * 1. the answer carries a signature labelled `sig1`, tagged `dassie`, alg
 *    `ed25519`, covering `@status`, `content-digest` (when there is a body),
 *    `@method;req`, `@target-uri;req` and, when the request sent one,
 *    `dassie-nonce;req`;
 * 2. the body's SHA-512 equals `Content-Digest`;
 * 3. the `keyid`'s two keys (Ed25519 ‖ SLH-DSA, base64url) hash to the node
 *    the client meant to reach: by default the first label of the URL's host;
 * 4. the Ed25519 signature verifies over the RFC 9421 signature base;
 * 5. `created` is within 300 s of now.
 */

import { createHash, createPublicKey, verify as edVerify } from "node:crypto";

/** `0d 2b0601040183a878058a770202`: the V2 fingerprint OID, length first. */
const FINGERPRINT_V2_OID = Buffer.from("0d2b0601040183a878058a770202", "hex");
const MAX_CLOCK_SKEW_S = 300;
const BASE32 = "abcdefghijklmnopqrstuvwxyz234567";

export interface CheckedRequest {
  method: string;
  /** The URL the client fetched, as the node sees it (`https://<host><path>`). */
  url: string;
  nonce?: string;
}

export interface CheckedResponse {
  status: number;
  headers: Record<string, string>;
  body: Buffer;
}

export type Verdict =
  | { ok: true; nodeId: string; keyid: string; created: number }
  | { ok: false; reason: string; nodeId?: string };

function base32(bytes: Uint8Array): string {
  let bits = 0;
  let value = 0;
  let out = "";
  for (const byte of bytes) {
    value = (value << 8) | byte;
    bits += 8;
    while (bits >= 5) {
      out += BASE32[(value >>> (bits - 5)) & 31];
      bits -= 5;
    }
  }
  if (bits > 0) out += BASE32[(value << (5 - bits)) & 31];
  return out;
}

/** The node ID of an Ed25519 key and an SLH-DSA key (32 bytes each). */
export function nodeIdFromKeys(ed25519: Buffer, slhDsa: Buffer): string {
  const input = Buffer.concat([
    FINGERPRINT_V2_OID,
    Buffer.from([ed25519.length]),
    ed25519,
    Buffer.from([slhDsa.length]),
    slhDsa,
  ]);
  return base32(createHash("sha256").update(input).digest().subarray(0, 24));
}

/** The components of a `Signature-Input` inner list, as written. */
function components(params: string): string[] | undefined {
  const open = params.indexOf("(");
  const close = params.indexOf(")");
  if (open !== 0 || close < 0) return undefined;
  const inner = params.slice(1, close).trim();
  return inner === "" ? [] : inner.split(/\s+/);
}

function param(params: string, name: string): string | undefined {
  const match = new RegExp(`;${name}=("([^"]*)"|(\\d+))`).exec(params);
  return match ? (match[2] ?? match[3]) : undefined;
}

function byteSequence(dict: string, label: string): Buffer | undefined {
  const match = new RegExp(`(?:^|,\\s*)${label}=:([A-Za-z0-9+/=]*):`).exec(dict);
  return match ? Buffer.from(match[1], "base64") : undefined;
}

export function checkNodeResponse(
  request: CheckedRequest,
  response: CheckedResponse,
  options: { expectedNodeId?: string; nowS?: number } = {},
): Verdict {
  const h = Object.fromEntries(
    Object.entries(response.headers).map(([k, v]) => [k.toLowerCase(), v]),
  );
  const input = h["signature-input"];
  const signatureField = h["signature"];
  if (!input || !signatureField) return { ok: false, reason: "unsigned" };
  if (!input.startsWith("sig1=")) return { ok: false, reason: "no sig1 label" };
  const params = input.slice("sig1=".length);
  const items = components(params);
  if (!items) return { ok: false, reason: "malformed Signature-Input" };
  if (param(params, "tag") !== "dassie") return { ok: false, reason: "not tagged dassie" };
  if (param(params, "alg") !== "ed25519") return { ok: false, reason: "not ed25519" };
  const hasBody = response.body.length > 0;
  const required = [
    `"@status"`,
    ...(hasBody ? [`"content-digest"`] : []),
    `"@method";req`,
    `"@target-uri";req`,
    ...(request.nonce !== undefined ? [`"dassie-nonce";req`] : []),
  ];
  for (const r of required) {
    if (!items.includes(r)) return { ok: false, reason: `signature does not cover ${r}` };
  }
  if (hasBody) {
    const digest = byteSequence(h["content-digest"] ?? "", "sha-512");
    const actual = createHash("sha512").update(response.body).digest();
    if (!digest || !digest.equals(actual)) return { ok: false, reason: "content-digest does not match the body" };
  }
  const keyid = param(params, "keyid") ?? "";
  const keys = Buffer.from(keyid, "base64url");
  if (keys.length !== 64) return { ok: false, reason: "keyid is not two 32-byte keys" };
  const ed25519 = keys.subarray(0, 32);
  const signer = nodeIdFromKeys(ed25519, keys.subarray(32));
  const expected = (options.expectedNodeId ??
    new URL(request.url).hostname.split(".")[0]).toLowerCase();
  if (signer !== expected) {
    return { ok: false, reason: `signed by another node (${signer}), expected ${expected}`, nodeId: signer };
  }
  const lines: string[] = [];
  for (const item of items) {
    const req = item.endsWith(";req");
    const name = item.replace(/;req$/, "").replace(/^"|"$/g, "");
    let value: string | undefined;
    if (name === "@status") value = String(response.status);
    else if (name === "@method") value = request.method;
    else if (name === "@target-uri") value = request.url;
    else if (name === "dassie-nonce") value = request.nonce;
    else if (!req) value = h[name];
    if (value === undefined) return { ok: false, reason: `no value for ${item}` };
    lines.push(`${item}: ${value}`);
  }
  lines.push(`"@signature-params": ${params}`);
  const base = Buffer.from(lines.join("\n"));
  const signature = byteSequence(signatureField, "sig1");
  if (!signature || signature.length !== 64) return { ok: false, reason: "malformed signature" };
  const key = createPublicKey({ key: { kty: "OKP", crv: "Ed25519", x: ed25519.toString("base64url") }, format: "jwk" });
  if (!edVerify(null, base, key, signature)) return { ok: false, reason: "signature does not verify", nodeId: signer };
  const created = Number(param(params, "created"));
  const now = options.nowS ?? Math.floor(Date.now() / 1000);
  if (!(Math.abs(now - created) <= MAX_CLOCK_SKEW_S)) return { ok: false, reason: "created out of range" };
  return { ok: true, nodeId: signer, keyid, created };
}
