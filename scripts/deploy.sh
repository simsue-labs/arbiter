#!/usr/bin/env bash
# Deploy GnoEscrow to a Gno network.
#
#   GNOKEY_PASS=… ./scripts/deploy.sh
#
# Environment:
#   GNOKEY        path to the gnokey binary              (default: gnokey)
#   GNOKEY_HOME   keyring directory                       (default: ~/.config/gno)
#   KEY_NAME      signing key                             (default: deploy)
#   REMOTE        RPC endpoint                            (default: onyx testnet)
#   CHAINID       chain id                                (default: onyx-1)
#   GAS_FEE       fee per gas                             (default: 1000000ugnot)
#   GAS_WANTED    gas limit                               (default: 200000000)
#   PKGPATH       package path   (default: gno.land/r/<deploy key address>/escrow)
set -euo pipefail

GNOKEY=${GNOKEY:-gnokey}
GNOKEY_HOME=${GNOKEY_HOME:-$HOME/.config/gno}
KEY_NAME=${KEY_NAME:-deploy}
REMOTE=${REMOTE:-https://rpc.latest.testnets.gno.land:443}
CHAINID=${CHAINID:-onyx-1}
GAS_FEE=${GAS_FEE:-1000000ugnot}
GAS_WANTED=${GAS_WANTED:-200000000}
ROOT="$(cd "$(dirname "$0")/.." && pwd)"

: "${GNOKEY_PASS:?set GNOKEY_PASS to the keyring passphrase}"
if [ -z "${PKGPATH:-}" ]; then
  ADDR=$(printf '%s\n' "$GNOKEY_PASS" | "$GNOKEY" list --home "$GNOKEY_HOME" \
    --insecure-password-stdin 2>/dev/null | awk -v k="$KEY_NAME" '$0 ~ " " k " " {for(i=1;i<=NF;i++) if($i=="addr:") print $(i+1)}')
  [ -n "$ADDR" ] || { echo "key $KEY_NAME not found in $GNOKEY_HOME" >&2; exit 1; }
  PKGPATH="gno.land/r/$ADDR/escrow"
fi

echo "network : $CHAINID ($REMOTE)"
echo "package : $PKGPATH"
echo "key     : $KEY_NAME in $GNOKEY_HOME"
echo

# Stage: the realm takes the .gno files and gnomod.toml, never the tests, and the
# module line is rewritten to the exact path being deployed — the chain stores the
# module path, so a mismatch is a silent way to lose a deploy on the inert policy.
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
cp "$ROOT"/*.gno "$STAGE"/
rm -f "$STAGE"/*_test.gno
printf 'module = "%s"\ngno = "0.9"\n' "$PKGPATH" > "$STAGE/gnomod.toml"
echo "staged: $(ls "$STAGE" | tr '\n' ' ')"
echo

printf '%s\n' "$GNOKEY_PASS" | "$GNOKEY" maketx addpkg \
  --home "$GNOKEY_HOME" \
  --insecure-password-stdin \
  -pkgpath "$PKGPATH" \
  -pkgdir "$STAGE" \
  -gas-fee "$GAS_FEE" \
  -gas-wanted "$GAS_WANTED" \
  -broadcast \
  -chainid "$CHAINID" \
  -remote "$REMOTE" \
  "$KEY_NAME"

echo
echo "Onyx parks a new package as inert; this says whether it is live yet:"
echo "  $GNOKEY query vm/qpkgmeta_json -remote $REMOTE -data \"$PKGPATH\""
echo "verdicts: https://gpas.onyx.testnets.gno.land"
