#!/bin/zsh
# A dev node restored from its phrase on an empty data directory, against its former peers'
# settlement channels, on Dassie's own `two-hubs` scenario, unpatched. Then control 1: the same
# node started from a copy of its data made when it stopped.
#
#   repro.sh <dassie checkout, built> <new state dir> <port offset> <out dir>
#
# The checkout must be Dassie 610efe75 with `pnpm install`, `node --run build:wasm`,
# `cargo build --bin dassie` and the fake ledger example built (../../notes/running-the-dev-network.md).
# Everything this starts it stops at the end. Not part of Dassie.
set -u
DASSIE=${1:?checkout} STATE=${2:?state dir} OFF=${3:?offset} OUT=${4:?out dir}
HERE=${0:A:h}
[[ -e $STATE ]] && { echo "state dir exists: use a new one"; exit 2; }
mkdir -p $OUT
. ~/.nvm/nvm.sh && nvm use 26 --silent
export DASSIE_DEV_STATE_DIR=$STATE
T=$DASSIE/apps/dev/.i4; S=$DASSIE/tests/e2e/.i4
mkdir -p $T $S
cp $HERE/phrase.ts $HERE/../s5-1-books/rpc.ts $HERE/../s5-1-books/opay.ts $HERE/../s6-1-recovery/respawn.ts $T/
cp $HERE/../s2-1-stream-pay/stream_pay.ts $DASSIE/tests/e2e/btp.ts $S/
ts() { date -u +%FT%TZ; }
cli() { (cd $DASSIE && node --run cli -- "$@" 2>&1); }
rpc() { (cd $DASSIE/apps/dev && node .i4/rpc.ts $STATE "$@" 2>&1); }
opay() { (cd $DASSIE/apps/dev && node .i4/opay.ts $STATE "$@" 2>&1); }
spay() { (cd $S && node stream_pay.ts $STATE "$@" 2>&1 & p=$!; for i in {1..60}; do kill -0 $p 2>/dev/null || break; sleep 1; done; kill $p 2>/dev/null && echo "no answer in 60 s"; wait $p 2>/dev/null) }
chans() { for n in d5 d6 d7; do echo "-- $n"; rpc $n listSettlementChannels | grep -E '"node"|settled|"sending"|Attempts'; done; }
HTTPS5=$((5005 + OFF)); HTTPS6=$((5006 + OFF))
d5pid() { pgrep -f "dassie daemon --http-port $((4005 + OFF)) " ; }

echo "== 1. start two-hubs $(ts)" | tee $OUT/steps.txt
(cd $DASSIE && DASSIE_LOG=debug node --run dev -- --scenario two-hubs --state-dir "$STATE" \
  --port-offset $OFF --no-proxy --headless --no-watch --dassie target/debug/dassie > $OUT/dev.log 2>&1 &)
for i in {1..60}; do grep -q "two-hubs is running" $OUT/dev.log 2>/dev/null && break; sleep 5; done
for i in {1..40}; do cli d5 status | grep -q "peers: 2" && cli d5 status | grep -q "4 of 4 validators" && break; sleep 5; done
echo "ready $(ts)" | tee -a $OUT/steps.txt

echo "== 2. payments d6 -> d5 x4 and d5 -> d6 x3, 1 XRP each $(ts)" | tee -a $OUT/steps.txt
for i in 1 2 3 4; do for try in 1 2 3; do opay d6 https://d5.localhost:$HTTPS5/.well-known/pay hub-xrpl-testnet-xrp+xrp 1000000000 p$i > $OUT/pay-p$i.txt; grep -q '"state":"completed"' $OUT/pay-p$i.txt && break; sleep 10; done; grep -o '"state":"[a-z]*"\|ERROR.*' $OUT/pay-p$i.txt | tail -1 | tee -a $OUT/steps.txt; done
for i in 1 2 3; do opay d5 https://d6.localhost:$HTTPS6/.well-known/pay hub-xrpl-testnet-xrp+xrp 1000000000 q$i > $OUT/pay-q$i.txt; grep -o '"state":"[a-z]*"\|ERROR.*' $OUT/pay-q$i.txt | tail -1 | tee -a $OUT/steps.txt; done
sleep 15
{ echo "== 3. before the stop $(ts)"; chans; cli d5 status; cli d5 hub status; } > $OUT/before.txt

echo "== 4. stop d5, copy its data, empty data directory, start it again $(ts)" | tee -a $OUT/steps.txt
D=$STATE/data/d5/state; P=$(d5pid)
ps -E -ww -p $P -o command= > $OUT/.d5.ps
sqlite3 -readonly "$D/dassie.sqlite3" "select config from asset_configs where asset='xrpl-testnet-account/0'" > $OUT/.asset.cfg
sqlite3 -readonly "$D/dassie.sqlite3" "select config from settlement_schemes where id='hub-xrpl-testnet-xrp'" > $OUT/.hub.cfg
(cd $DASSIE/apps/dev && node .i4/phrase.ts d5) > $OUT/.d5.phrase
kill -TERM $P; while kill -0 $P 2>/dev/null; do sleep 1; done
cp -Rc $D $OUT/.d5-copy; mv $D $OUT/.d5-old; mkdir $D
(cd $DASSIE && DASSIE_CHECKOUT=$DASSIE node apps/dev/.i4/respawn.ts $OUT/.d5.ps $OUT/d5-restored.log | head -1) | tee -a $OUT/steps.txt
sleep 5
{ cli d5 setup --passphrase-file $OUT/.d5.phrase --hub none
  cli d5 setup --passphrase-file $OUT/.d5.phrase --asset "xrpl-testnet-account/0=$(cat $OUT/.asset.cfg)" \
    --scheme xrpl-testnet-xrp --scheme "hub-xrpl-testnet-xrp=$(cat $OUT/.hub.cfg)"; } 2>&1 | sed "s#$OUT#<out>#g" | tee -a $OUT/steps.txt

echo "== 5. watch 3 minutes $(ts)" | tee -a $OUT/steps.txt
sleep 180
{ echo "== after the restore $(ts)"; chans; cli d5 status; cli d5 hub status; cli d6 hub status; cli d7 hub status; } > $OUT/after.txt
echo "restored d5 -> d6, STREAM: $(spay d5 d6 100000000 hub-xrpl-testnet-xrp+xrp | tail -1)" | tee -a $OUT/steps.txt
echo "restored d5 hub withdraw 5 XRP: $(cli d5 hub withdraw hub-xrpl-testnet-xrp 5 | grep Moving)" | tee -a $OUT/steps.txt
sleep 45; cli d5 hub status | grep -E "Account|Moved" | tee -a $OUT/steps.txt

echo "== 6. control 1: put the copy back $(ts)" | tee -a $OUT/steps.txt
P=$(d5pid); kill -TERM $P; while kill -0 $P 2>/dev/null; do sleep 1; done
mv $D $OUT/.d5-restored; cp -Rc $OUT/.d5-copy $D
(cd $DASSIE && DASSIE_CHECKOUT=$DASSIE node apps/dev/.i4/respawn.ts $OUT/.d5.ps $OUT/d5-from-copy.log | head -1) | tee -a $OUT/steps.txt
sleep 60
{ echo "== from the copy $(ts)"; chans; cli d5 status; cli d5 hub status; } > $OUT/copy.txt
echo "d5 from copy -> d6, STREAM: $(spay d5 d6 100000000 hub-xrpl-testnet-xrp+xrp | tail -1)" | tee -a $OUT/steps.txt

echo "== 7. summary $(ts)" | tee -a $OUT/steps.txt
START=$(grep -n "error d5 exited" $OUT/dev.log | head -1 | cut -d: -f1)
tail -n +$START $OUT/dev.log | grep "refused our settlement" | awk '{print $1, $(NF-1), $NF}' | sort | uniq -c | tee -a $OUT/steps.txt
tail -n +$START $OUT/dev.log | grep -E "reason=ShortOfRoom" | awk '{print $1, $(NF-1), $NF}' | sort | uniq -c | tee -a $OUT/steps.txt

echo "== stop $(ts)" | tee -a $OUT/steps.txt
P=$(d5pid); [[ -n $P ]] && kill -TERM $P
kill -TERM "$(cat $STATE/dev.pid)"; sleep 15
rm -rf $OUT/.d5.phrase $OUT/.d5.ps $OUT/.d5-copy $OUT/.d5-old $OUT/.d5-restored $T $S
pgrep -fl "dassie daemon --http-port $((4001 + OFF))|dassie daemon --http-port $((4005 + OFF))" || echo "nothing of this run left" | tee -a $OUT/steps.txt
