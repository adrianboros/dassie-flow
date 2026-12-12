# routes.ts and pay.sh

Record the route a payment took on a running `kidgarten-demo` dev network (see
`../../notes/demo-network.md`). Used in `../../evidence/s3-2-gate.md`. Not part of Dassie; they
change nothing in it and only read the nodes' owner RPC.

- **`routes.ts`** reads each node's packet trace (`listPackets`, d1–d10), joins the records of one
  Prepare across nodes by its execution condition (the same on every hop, per Dassie's
  `proto/dassie/owner/v1/debug.proto`), orders the hops from the payer's BTP endpoint onwards and
  prints each distinct route with how many packets took it, the amount that entered the first hop
  and left the last, and whether all hops fulfilled or where it was rejected. A hop reads
  `node[from ledger-in -> to ledger-out]`; `btp:N` is a BTP client of that node, `local:N` one of
  its own endpoints (a STREAM receiver). Node IDs are mapped to `dN` for the demo's slots.
  It pages through each node's whole trace (`after`, 1000 a call; the trace lists oldest first):
  before 12 Dec it read only the oldest 1000 packets per node, so on a busy node the later hops
  of a payment were missing and a route ended early in the output (found in
  `../../evidence/s5-1-f5.md`).

      node routes.ts <state-dir> <since unix ms> [until unix ms]

- **`pay.sh`** wraps one payment with `../s2-1-stream-pay/stream_pay.ts`: balances of payer, payee
  and d5 before and after, the payment, then `routes.ts` over the payment's time window. Writes
  `<label>.txt` in the current directory.

      DASSIE=<dassie checkout> PAY=<scratch dir> STATE=<state dir> \
        ./pay.sh p1 d8 d6 1000000000 hub-xrpl-testnet-dsusd+usd hub-xrpl-testnet-dsusd+usd

Set up the scratch directory as `../s2-1-stream-pay/README.md` says, and copy `routes.ts` into it.
