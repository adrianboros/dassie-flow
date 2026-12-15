# 15 Dec tests — D1, D10, the view's catch-up, D9/F2

Date: 2026-12-15 · Dassie revision: `610efe75` plus the three demo patches (`e1e093a3`)

## Built
- [`../evidence/s15dec-tests.md`](../evidence/s15dec-tests.md): a table per test.
- [`../evidence/s15dec-capture/catchup-check.js`](../evidence/s15dec-capture/catchup-check.js): a
  console snippet that compares the `/view` page with `/view/log.jsonl`; three phone captures of D9/F2.
- Three lines and a bullet group added to [`../demo-checklist.md`](../demo-checklist.md).
- No code in Dassie or in this repository changed.

## Found
- *Runtime observation:* D1 and D10 from a clean network end in the totals `s4-3-d1.md` and `s4-3-d10.md` expect.
- *Runtime observation:* the view caught up without a `seq` gap and without an event drawn lacking a log line after a dropped socket, a reload and a reopened tab, each during a payment; page and a fresh replay had the same digest.
- *Runtime observation:* D9/F2 finished cleanly twice: stuck while d5 was down (about 4 min), done 80 and 85 s after d5 was started again, exactly 25.00 USD.
- *Inference:* D9/F2 is only fit as an optional, prepared segment (details in the evidence).

## Left
- A network-caused socket drop on the view and a full desktop browser window were not tried.
- The payer screen gives no reason for the wait during an outage; the dev server does not restart a stopped node.
- New payments during the outage were not retried (`s6-1-d9-f2.md` has them).

## AI use
- Model and task: Claude Sonnet 5.5 (Claude Code), asked to run D1 and D10 from clean, the view's catch-up check and D9/F2 twice as tests on clean networks, and to record them.
- Corrections: no person corrected it. It got several things wrong on its own and fixed them: it used `timeout`, which macOS lacks; typed a passphrase into pages still loading (twice lost, once kept only in part); used a wrong wallet tab among the many Safari tabs; tried to pay a D10 pledge with no payer node; read the `respawn.ts` header too lightly, and noticed the `PID TTY TIME` prefix on the saved `ps` line only when checking the file before first use.
- Usage: the tool reported no token or cost figure to this session; none is recorded here.
