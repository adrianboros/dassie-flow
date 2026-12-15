// Prints the phrase of dev node dN in the test realm, as apps/dev/src/vanity.ts derives it.
import { phraseFromSecret } from "@dassie/wasm";
import table from "../vanity.json" with { type: "json" };
const n = Number(process.argv[2].replace(/^d/, ""));
const entry: any = (table as any)[String(n - 1)];
const secret: string = entry[0];
const made = phraseFromSecret(Uint8Array.fromHex(secret), "test", 0);
console.log(made.text); made.free();
