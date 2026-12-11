# Arbiter — two-party escrow with a named arbiter, on Gno.land

[![gno test](https://github.com/simsue-labs/arbiter/actions/workflows/test.yml/badge.svg)](https://github.com/simsue-labs/arbiter/actions/workflows/test.yml)


A buyer locks GNOT against a memo and a seller. The buyer releases it, the seller
hands it back, and either of them can open a dispute that only the arbiter named
at opening can close. Every state change pays out **in the same transaction**, so
the realm's balance is exactly what open deals are holding and nothing else: no
pot that survives a deal, nothing to drain or freeze.

Built for **Gnome Tavern** (Gno.land hackathon). MIT.

## Live on the Onyx testnet

| what | where |
| --- | --- |
| realm | `gno.land/r/g1clg66ctg04upf7tpaww5nmt0ymmuq0evm095h8/escrow/v2` |
| web | https://onyx.testnets.gno.land/r/g1clg66ctg04upf7tpaww5nmt0ymmuq0evm095h8/escrow/v2 |
| deal page | https://onyx.testnets.gno.land/r/g1clg66ctg04upf7tpaww5nmt0ymmuq0evm095h8/escrow/v2:deal/2 |
| deploy tx | height 1,784,361, 17,202,725 gas, chain `onyx-1` |
| package status | `vm/qpkgmeta_json` → `live` |

Two deals were opened, moved and closed on the live realm with the demo keys
(`scripts/seed.sh`): **deal 1** alice locks 5 GNOT for bob, alice releases, bob is
paid; **deal 2** bob locks 3 GNOT for alice, alice disputes a late delivery, the
arbiter carol rules and the buyer is refunded. With both deals closed the realm's
own account (`g16hzpzetjs50s8evf26egqhn6w9648mnqf9lpjm`, the package account of
this path) reads empty on `bank/balances`; while a deal is held it holds that
deal's amount and nothing more.

### Onyx parks new packages as inert

Onyx runs with `vm:p:code_submission_policy = "inert"`: `addpkg` returns `OK!` and
`success:true` immediately, but the package is parked until an automatic approver
enables it — and a package the approver cannot type-check stays in the review
queue while looking exactly like a successful deploy. `vm/qpkgmeta_json` is the
query that tells you which it is (`inert` / `live` / `absent`), and
https://gpas.onyx.testnets.gno.land lists the verdict.

This cost us a deploy: the first version imported `fmt`, which this Gno release no
longer ships as a stdlib (`gno lint` says `could not import fmt (unknown import
path "fmt")` while `gno test` still passes locally). The realm stayed `inert` and
looked deployed. Rendering without `fmt` — `strconv` plus a small amount formatter
— passed the approver and went `live` within a minute. Run `gno lint .` before
deploying, not just `gno test`.

## The calls

| call | who | what happens |
| --- | --- | --- |
| `Open(seller, arbiter, memo)` + attached ugnot | buyer | creates a deal in `held`, returns its id |
| `Release(id)` | buyer | pays the seller, state `released` |
| `Refund(id, note)` | seller or arbiter | returns the money to the buyer, state `refunded` |
| `Dispute(id, reason)` | buyer or seller | freezes the deal in `disputed` |
| `Resolve(id, toSeller, note)` | arbiter only | rules: pays the seller or refunds the buyer |

Every entry point calls `assertUserCall(cur)`, so an intermediary realm cannot
act with its own identity. `Render("/")` lists every deal; `Render("deal/<id>")`
is the deal page with the call each side can make next.

## Why the rules are testable

The crossing functions only read the caller, the attached coins and the
arguments; every check lives in a plain function (`checkOpen`, `checkRelease`,
`checkRefund`, `checkDispute`, `checkResolve`) that a test calls directly, so a
refusal is asserted without a cross-frame `panic` (which Gno cannot recover
inside a test). The suite covers the happy paths with real banker transfers, a
second release, a stranger touching a deal, a party trying to rule its own
dispute, a release attempted on a frozen deal, memo cleaning, and the 404 render.

```bash
export GNOROOT=/path/to/gno   # gnolang/gno v1.8.1
gno lint . && gno test .      # clean lint, 9 tests, ok
```

## Deploy

```bash
export GNOKEY_PASS=…          # keyring passphrase for the deploy key
./scripts/deploy.sh           # gno.land/r/<deploy key address>/escrow/<version>
```

`scripts/deploy.sh` stages the package without `*_test.gno`, writes the
`gnomod.toml` module line to the exact path being deployed (the chain stores the
module path), and prints the `vm/qpkgmeta_json` query that says whether the
package went live.

## Files

| file | what |
| --- | --- |
| `escrow.gno` | state, rules, and the five crossing functions |
| `render.gno` | `/` list and `deal/<id>` page, links built from the realm frame |
| `escrow_test.gno` | 9 tests, real banker transfers |
| `gnomod.toml` | module path (rewritten to the deployed path by the script) |
| `scripts/deploy.sh` | stage + `addpkg` + status check |
| `scripts/seed.sh` | the two live demo deals |
| `docs/demo.mp4` | 55-second demo drawn from the live realm |
