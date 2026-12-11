#!/usr/bin/env bash
# Seed GnoEscrow on Onyx: one deal released, one disputed then ruled.
set -uo pipefail
cd /workspace/work/gnome_tavern
GNOKEY=./bin/gnokey
KEYS=$PWD/keys
P=${P:-gno.land/r/g1clg66ctg04upf7tpaww5nmt0ymmuq0evm095h8/escrow/v1}
REMOTE=${REMOTE:-https://rpc.latest.testnets.gno.land:443}
CHAINID=${CHAINID:-onyx-1}
DPASS='demo-pass-2026'
A=g198gf7ug9saujpduka8av5wr472julqtl8klwyy   # alice
B=g1ypm5jf6zfdym0r3xh0s470vpf5a65kk9hcnnxn   # bob
C=g12enmu9s3a0kzxlutjm4ucx8v9dj908rfhz9gvl   # carol, the arbiter

call() { # call <key> <func> [args...] ; optional SEND env for attached ugnot
  local key=$1 fn=$2; shift 2
  local args=()
  for x in "$@"; do args+=(-args "$x"); done
  local send=()
  [ -n "${SEND:-}" ] && send=(-send "$SEND")
  printf '%s\n' "$DPASS" | timeout 200 "$GNOKEY" maketx call --home "$KEYS" --insecure-password-stdin \
    -pkgpath "$P" -func "$fn" "${args[@]}" "${send[@]}" \
    -gas-fee 1000000ugnot -gas-wanted 30000000 -broadcast -chainid "$CHAINID" -remote "$REMOTE" "$key" 2>&1 \
    | grep -E "OK!|Error|Data:|GAS USED" | head -3
  sleep 5
}

echo "== deal 1: alice locks 5 GNOT for bob, carol as arbiter"
SEND=5000000ugnot call alice Open "$B" "$C" "Design work: landing page"
echo "== deal 1: alice releases to bob"
call alice Release 1

echo "== deal 2: bob locks 3 GNOT for alice"
SEND=3000000ugnot call bob Open "$A" "$C" "Rush delivery of copy"
echo "== deal 2: alice disputes (late delivery)"
call alice Dispute 2 "Copy arrived a day late"
echo "== deal 2: carol rules, refund"
call carol Resolve 2 false "Late: refunded in full"

echo "== state"
timeout 40 "$GNOKEY" query vm/qrender -remote "$REMOTE" -data "$P:" 2>&1 | sed -n 's/^data: //p'
