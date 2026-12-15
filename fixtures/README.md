# Fixtures

Synthetic data the harness seeds from, as JSON: wallets of the demo network, organisations,
people, collectors, families, collections, obligations with their schedules, simulated payers'
reads, expected totals, and scripted failure cases. No real names, no personal data, no real
keys. Any other implementation can read them: JSON plus a JSON Schema, no stack assumed.

| File | What it holds |
|---|---|
| [`fixtures.schema.json`](fixtures.schema.json) | JSON Schema (draft 2020-12) for every file here |
| [`directory.json`](directory.json) | The demo network's wallet addresses, organisations, people, five collectors (school, teacher, parent, association, school's XRP address) and the 20 trip families |
| [`d2-school-trip.json`](d2-school-trip.json) | A school trip: 20 obligations, 3 live payers, 17 simulated |
| [`collector-variants.json`](collector-variants.json) | The same small trip with the school, a teacher and a parent as collector |
| [`schedules.json`](schedules.json) | Instalment schedules; a collection with the signup payment on and one with it off |
| [`d3-split.json`](d3-split.json) | One expense split between two beneficiaries |
| [`d10-fundraiser.json`](d10-fundraiser.json) | A fundraiser with a 1,000-unit target |
| [`s3-chain-trip.json`](s3-chain-trip.json) | Optional chain, first leg: the teacher collects 25 USD from each of two parents (DSUSD and XRP), 50 in all |
| [`s3-chain-deposit.json`](s3-chain-deposit.json) | Optional chain, second leg: the teacher pays the school one obligation of 50 USD; the amount is typed, not linked to the first leg |
| [`network-payments.json`](network-payments.json) | One obligation each for the direct, cross-asset, routed, settlement-run and outage scenarios |
| [`failure-cases.json`](failure-cases.json) | Scripted cases: expiry, partial payment, duplicate receipt, and the cases beside them |
| [`validate.ts`](validate.ts) | Validates the set; see below |

How the files map to scenarios and to the properties of [`../notes/money-rules.md`](../notes/money-rules.md),
and the choices made in them: [`../notes/fixtures.md`](../notes/fixtures.md).

## Validate

From the repository root, with Node 26 and a `node_modules` folder that holds `ajv` (8) and
`ajv-formats` (2), for example Dassie's installed workspace:

    node fixtures/validate.ts <path to that node_modules>

It checks each file against the schema with Ajv 8 (draft 2020-12, strict except `strictTypes`),
then what a schema cannot: ids unique and references resolving across the files, sums, schedules,
wallet hosts taken from `notes/demo-network.md`, nothing real, the totals each file expects, and a
replay of every scripted case. It prints `all fixtures valid` and exits 0, or lists the failures.
