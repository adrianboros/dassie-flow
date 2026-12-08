#!/bin/zsh
# Pays once and records it: payer, payee and d5 balances before and after, the
# stream_pay.ts output, and the route of every packet sent meanwhile (routes.ts).
#   DASSIE=<dassie checkout> PAY=<scratch dir with stream_pay.ts and routes.ts> STATE=<state dir> \
#     pay.sh <label> <from dN> <to dN> <amount> <pay ledger> [receive ledger]
: ${DASSIE:?} ${PAY:?} ${STATE:?}
. ~/.nvm/nvm.sh && nvm use 26 --silent; export DASSIE_DEV_STATE_DIR=$STATE
L=$1; shift
bal() { (cd $DASSIE && for n in "$@"; do echo "== $n"; node --run cli -- $n status 2>&1 | sed -n '/Balances/,/Hub/p' | grep -v "^  Hub"; done) }
{
echo "## $L: $*"; echo "### before"; bal $1 $2 d5
t0=$(($(date +%s)*1000)); echo "### pay (start $t0)"
(cd $PAY && node stream_pay.ts $STATE "$@" 2>&1)
t1=$(($(date +%s)*1000+1000)); sleep 3
echo "### after"; bal $1 $2 d5
echo "### route (packets received $t0..$t1, joined by condition)"
(cd $PAY && node routes.ts $STATE $t0 $t1 2>&1)
} | sed "s#$HOME#~#g" | tee "$L.txt"
