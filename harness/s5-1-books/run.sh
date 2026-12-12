#!/bin/zsh
# One recorded owner payment: books of payer, payee and d5 before/after, the payment, the route.
#   run.sh <label> <from dN> <to dN> <recipient> <ledger> <receive amount>
. ~/.nvm/nvm.sh && nvm use 26 --silent
S=${STATE:?}; L=${LOGS:?}
lab=$1 from=$2 to=$3 rcpt=$4 led=$5 amt=$6
cd "$(dirname "$0")"
{
echo "## $lab: $from -> $to ($rcpt) on $led, receive $amt"
echo "### books before"; for n in $from $to d5; do node books.ts $S $n; done
t0=$(($(date +%s)*1000-1000))
echo "### payment"; node opay.ts $S $from "$rcpt" "$led" "$amt" "$lab"
sleep 4; t1=$(($(date +%s)*1000))
echo "### books after"; for n in $from $to d5; do node books.ts $S $n; done
echo "### route ($t0..$t1)"; node routes.ts $S $t0 $t1
} 2>&1 | sed "s#$HOME#~#g" | tee $L/$lab.txt
