// respawn.ts <saved ps -E line> <log file> [KEY=VALUE ...]
// Starts again, detached, a process whose command line and environment `ps -E -ww` printed,
// from the Dassie checkout named by DASSIE_CHECKOUT (else the current folder), with the given variables replaced ("KEY=" removes one).
import { readFileSync, openSync } from "node:fs";
import { spawn } from "node:child_process";
const [saved, log, ...over] = process.argv.slice(2);
const line = readFileSync(saved, "utf8").trim();
const parts = line.split(/ (?=[A-Z][A-Z0-9_]*=)/);
const argv = parts[0].split(" ");
const env: Record<string, string> = {};
for (const p of parts.slice(1)) { const i = p.indexOf("="); env[p.slice(0, i)] = p.slice(i + 1); }
for (const o of over) { const i = o.indexOf("="); const k = o.slice(0, i), v = o.slice(i + 1); if (v === "") delete env[k]; else env[k] = v; }
const out = openSync(log, "a");
const child = spawn(argv[0], argv.slice(1), { cwd: process.env.DASSIE_CHECKOUT ?? ".", env, detached: true, stdio: ["ignore", out, out] });
console.log(`${new Date().toISOString()} pid ${child.pid}: ${argv.join(" ")}`);
for (const k of Object.keys(env).filter((k) => k.startsWith("DASSIE_"))) console.log(`  ${k}=${env[k].slice(0, 120)}`);
child.unref();
