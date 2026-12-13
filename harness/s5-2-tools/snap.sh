#!/bin/zsh
# snap.sh <label> [oid]: print a UTC time and the obligation's snapshot (attempts, receipts and
# totals per leg), read from the running harness through ctl.sh.
here=${0:A:h}
echo "--- $1 $(date -u +%H:%M:%S) UTC"
"$here/ctl.sh" "System.put_env(\"SNAP_OID\", \"${2:-o-d3-a}\"); Code.eval_file(\"$here/snap.exs\") |> elem(0)"
