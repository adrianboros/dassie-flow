// Validates the adapter contract's examples against its JSON Schema.
//
//   node notes/adapter-contract-examples/validate.ts <node_modules dir holding ajv and ajv-formats>
//
// Every *.json in this folder must validate; every file in invalid/ must not.
// Uses Ajv 8 (JSON Schema draft 2020-12) with ajv-formats, in strict mode except
// strictTypes, which only asks for redundant "type" keywords.
// Node 26 runs this file as is (type stripping); no build step.

import { createRequire } from "node:module";
import { readFileSync, readdirSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const modules = process.argv[2];
if (!modules) {
  console.error("usage: node validate.ts <node_modules dir holding ajv and ajv-formats>");
  process.exit(2);
}
const require = createRequire(join(resolve(modules), "noop.js"));
const Ajv2020 = require("ajv/dist/2020").default;
const addFormats = require("ajv-formats").default;

const here = dirname(fileURLToPath(import.meta.url));
const schemaPath = join(here, "..", "adapter-contract.schema.json");
const ajv = new Ajv2020({ strict: true, strictTypes: false, strictRequired: false, allErrors: true });
addFormats(ajv);
const validate = ajv.compile(JSON.parse(readFileSync(schemaPath, "utf8")));

let unexpected = 0;
function check(file: string, expectValid: boolean): void {
  const ok = validate(JSON.parse(readFileSync(file, "utf8"))) as boolean;
  const asExpected = ok === expectValid;
  if (!asExpected) unexpected++;
  console.log(`${asExpected ? "ok  " : "FAIL"} ${expectValid ? "valid  " : "invalid"} ${file.slice(here.length + 1)}`);
  if (!asExpected && !ok) console.log(JSON.stringify(validate.errors?.slice(0, 6), null, 1));
}

const json = (dir: string) => readdirSync(dir).filter((f) => f.endsWith(".json")).sort();
for (const f of json(here)) check(join(here, f), true);
for (const f of json(join(here, "invalid"))) check(join(here, "invalid", f), false);
console.log(unexpected === 0 ? "all as expected" : `${unexpected} unexpected`);
process.exit(unexpected === 0 ? 0 : 1);
