#!/bin/zsh
# f6watch.sh <label> <in-flight payment id or ""> <max s>: run right after the stopped node d5 is started again. Every 5 s:
# d5's peer count, d9's uplink line, a quote d9 -> school and d10 -> school (cross-asset; no money moves), and an
# in-flight payment of d8's. Needs STATE, LOGS and HTTPS_BASE as d9run.sh. Each quote makes an empty incoming payment
# on the school; polled every 2 s, the school answered 429 now and then.
# The recorded logs print this line with the labels d8uplink and q8 (an earlier copy, with the port written out);
# the node watched was d8 on network A and d9 on network B.
HERE=${0:A:h}
. ~/.nvm/nvm.sh && nvm use 26 --silent
S=${STATE:?}; L=${LOGS:?}; B=${HTTPS_BASE:-41000}; lab=$1; pay=$2; max=${3:-300}
cd "${DASSIE_CHECKOUT:?}"; export DASSIE_DEV_STATE_DIR=$S
t0=$(($(date +%s)*1000)); echo "t0 $(date -u +%FT%TZ) $t0"
cd "$HERE"
q8=""; q10=""; done8=""
school="https://d6.localhost:$((B+6))/pay/dsusd"
while :; do
  now=$(($(date +%s)*1000)); dt=$(( (now-t0)/1000 ))
  u8=$(cd "${DASSIE_CHECKOUT:?}" && node --run cli -- d9 status 2>&1 | grep -A1 "Uplinks" | tr -s ' ' | tr '\n' ' ' | cut -c1-110)
  p5=$(cd "${DASSIE_CHECKOUT:?}" && node --run cli -- d5 status 2>&1 | grep -o "peers: [0-9]*\|not running\|cannot\|connect" | head -1)
  r8=$(node rpc.ts $S d9 quoteSend "{\"recipient\":\"$school\",\"ledger\":\"hub-xrpl-testnet-dsusd+usd\",\"amount\":{\"case\":\"receiveAmount\",\"value\":\"1000000n\"},\"note\":\"\"}" 2>&1 | grep -o '"debitAmount": "[0-9]*"\|ERROR.*' | head -1 | cut -c1-80)
  r10=$(node rpc.ts $S d10 quoteSend "{\"recipient\":\"$school\",\"ledger\":\"hub-xrpl-testnet-xrp+xrp\",\"amount\":{\"case\":\"receiveAmount\",\"value\":\"1000000n\"},\"note\":\"\"}" 2>&1 | grep -o '"debitAmount": "[0-9]*"\|ERROR.*' | head -1 | cut -c1-80)
  ps=""; [ -n "$pay" ] && ps=$(node rpc.ts $S d8 listOutgoingPayments 2>/dev/null | node -e 'let s="";process.stdin.on("data",d=>s+=d).on("end",()=>{const p=JSON.parse(s).payments.find(x=>x.id===process.argv[1]);console.log(p?p.state+" "+p.sentAmount+" "+p.failure:"?")})' $pay)
  echo "+${dt}s d5[$p5] d9uplink[$u8] q9[$r8] q10x[$r10] inflight[$ps]"
  [[ "$r8" == *debitAmount* && -z "$q8" ]] && q8=$dt && echo "FIRST QUOTE d9->d6 at +${dt}s"
  [[ "$r10" == *debitAmount* && -z "$q10" ]] && q10=$dt && echo "FIRST QUOTE d10->d6 at +${dt}s"
  [[ -n "$q8" && -n "$q10" && ( -z "$pay" || "$ps" != sending* ) ]] && break
  [ $dt -gt $max ] && echo "GAVE UP at +${dt}s" && break
  sleep 5
done
