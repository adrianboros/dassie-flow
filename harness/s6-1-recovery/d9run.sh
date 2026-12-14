#!/bin/zsh
# d9run.sh <label> <signal>: d8 pays the school 20 USD; d5 gets <signal> 4 s in; then new payments with d5 down.
# Needs STATE (dev state dir), LOGS (output dir) and HTTPS_BASE: 5000 + the port offset (node N listens on HTTPS_BASE + N; 41000 at offset 36000).
. ~/.nvm/nvm.sh && nvm use 26 --silent
cd "${0:A:h}"
S=${STATE:?}; L=${LOGS:?}; B=${HTTPS_BASE:-41000}; lab=$1; sig=$2
F='^[a-zA-Z ]*at [0-9]*\|"state":"[a-z]*"\|"sentAmount":"[0-9]*"\|"failure":"[^"]*"\|ERROR.*\|[0-9]*s: .*'
d5pid=$(lsof -nP -t -iTCP:$((B+5)) -sTCP:LISTEN)
echo "== $lab: d5 pid $d5pid"
[ -n "$d5pid" ] || { echo "no process listens on d5's port $((B+5)): check HTTPS_BASE"; exit 1; }
node books.ts $S d8 > $L/$lab-d8-books-before.txt; node books.ts $S d6 > $L/$lab-d6-books-before.txt
node opay.ts $S d8 https://d6.localhost:$((B+6))/pay/dsusd hub-xrpl-testnet-dsusd+usd 20000000000 > $L/$lab-pay-inflight.txt 2>&1 &
p=$!
sleep 4
echo "kill -$sig d5 at $(date -u +%FT%T) ($(($(date +%s)*1000)))"; kill -$sig $d5pid
while kill -0 $d5pid 2>/dev/null; do sleep 0.2; done; echo "d5 gone at $(date -u +%FT%T)"
wait $p; echo "-- in-flight payment d8 -> d6 20 USD"; grep -o "$F" $L/$lab-pay-inflight.txt
echo "-- new payment d8 -> d6 1 USD, d5 down"; node opay.ts $S d8 https://d6.localhost:$((B+6))/pay/dsusd hub-xrpl-testnet-dsusd+usd 1000000000 > $L/$lab-pay-new-d8.txt 2>&1; grep -o "$F" $L/$lab-pay-new-d8.txt
echo "-- new payment d9 (one uplink) -> d6 1 USD, d5 down"; node opay.ts $S d9 https://d6.localhost:$((B+6))/pay/dsusd hub-xrpl-testnet-dsusd+usd 1000000000 > $L/$lab-pay-new-d9.txt 2>&1; grep -o "$F" $L/$lab-pay-new-d9.txt
echo "-- new payment d10 -> d7 1 XRP, d5 down"; node opay.ts $S d10 https://d7.localhost:$((B+7))/pay/xrp hub-xrpl-testnet-xrp+xrp 1000000000 > $L/$lab-pay-new-d10-d7.txt 2>&1; grep -o "$F" $L/$lab-pay-new-d10-d7.txt
echo "-- new payment d10 -> d6 1 USD (cross-asset), d5 down"; node opay.ts $S d10 https://d6.localhost:$((B+6))/pay/dsusd hub-xrpl-testnet-xrp+xrp 1000000000 > $L/$lab-pay-new-d10-d6.txt 2>&1; grep -o "$F" $L/$lab-pay-new-d10-d6.txt
node books.ts $S d8 > $L/$lab-d8-books-after.txt; node books.ts $S d6 > $L/$lab-d6-books-after.txt
node rpc.ts $S d6 listIncomingPayments '{"limit":1000}' > $L/$lab-d6-incoming.json
