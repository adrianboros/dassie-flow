# CR1 — hop naming in the network view's feed

Date: 2026-12-14 · Dassie revision: `610efe75602a6b7e6ecbf0b3de6605c39c51a8c5`

## Built

- `harness/network-view-feed/hop-naming.ts` and its test `hop-naming.test.ts`; `feed.ts` uses it and
  no longer joins a packet's condition across nodes' streams; the feed's README and
  `notes/network-view-events.md` (hop naming, `basis` values, `to` may be `null`) updated.
- [`../evidence/s6-cr1-hop-naming.md`](../evidence/s6-cr1-hop-naming.md) with the log of one network run
  ([`../evidence/s6-cr1-logs/`](../evidence/s6-cr1-logs/)).

## Found

- *Source:* a node's packet stream already reports `destination_node` (the far peer's node ID) at the
  pin, so no join is needed; no expiry is reported, so the per-hop-field idea could not be used.
- *Runtime observation:* in one network run, two payments (d9 → d5 → d6, d10 → d5 → d6 cross-asset),
  2261 hops, all named from `destination_node`, 0 unplaced, only the pairs d9–d5, d5–d6, d10–d5.
- *Runtime observation (test):* the former join misnames or drops a hop in 3 of the 6 arrival orders
  of a three-node packet; the new naming gets all six right.

## Left

- The old bug was not reproduced on a live network, and no route longer than two hops was run.
- The payments were STREAM from the harness folder's script, not the Open Payments adapter.

## AI use
- Model and task: Claude Sonnet 5.5 (Claude Code), asked to fix CR1 in the network view's feed, test it, verify it on one network run, and record it.
- Corrections: it was asked to join on a per-hop field and found from source that the stream carries the far node's ID directly, so it replaced the join instead; no person corrected it.
- Usage: not reported as tokens or cost by the tool in this session; the app's usage view is the record.
