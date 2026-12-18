# Cross-asset payment size: four networks

Date: 2026-12-18 · Dassie revision: `610efe75` with the demo patches (the run-through's build;
nothing in Dassie was changed)

## Built

- [`evidence/s18dec-cross-asset-size.md`](../evidence/s18dec-cross-asset-size.md) and its logs in
  `evidence/s18dec-cross-asset-size/`: nine payments from XRP into the school's dollars on four
  fresh `kidgarten-demo` networks. They are 50 USD with d5's default curve, 50, 75 and 100 USD with
  d5's k set to 0, 75 USD with the default curve, and 40, 25, 25 and 40 USD in a row with the
  default curve.

## Found

- *Runtime observation:* a single 50 USD payment fails again, to the same amounts as on 13 December
  (99.3 XRP sent, 49.398 USD delivered). A 75 USD payment stops at the same point.
- *Runtime observation:* with d5's k at 0, 50, 75 and 100 USD all completed at spot. With k at 5 %,
  130 USD passed in four payments of at most 40 USD.
- *Inference:* the limit is how far one payment moves Kidgarten's node's pricing curve. At k = 5 %
  the rate is about 1 % below spot after about $50 one way, which uses up the quote's 1 % margin. It
  scales with the converter's inventory (about 5 % of its value) and resets with each new quote.
  Details and the arithmetic are in the evidence.

## Left

- Afterwards, at the owner's request, `report.md` (§2 table, D4 row, §3, §5 table),
  `presentation-v3/talk.md` (primer, D4, result, answers 6 and 11) and the deck (D4 notes, the
  Result slide and its notes) were changed to state the per-payment limit. `demo-script.md`,
  `occ-handoff.md` and the notes still say a 50 USD payment failed, which stays true; they were
  not changed.
- Not run: a parent's node as payer (port 443 was held by Docker, so the forwarder could not start;
  d7 paid instead), a larger d5 inventory, a k between 0 and 5 %.

## AI use
- Model and task: Claude Opus 5.5, asked to explain the report's answer on what does not work and
  to run more tests of payments above 50 USD, which the owner thought should not fail.
- Corrections: the first quotes from a parent's node failed with 401 because the forwarder could
  not take port 443, so the payer was changed to the association's node. A balance watcher from a
  trial run was left running and was stopped. No person corrected anything.
- Usage: see the session's other record, `as-built/docs-server.md`, for the context figures the app
  reported. The tool gives no per-session cost.
