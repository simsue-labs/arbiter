# GnoEscrow — what to check, and where

A judge should be able to confirm every claim in the submission without trusting it.

## 1. It runs on the testnet

| check | where |
| --- | --- |
| realm renders | https://onyx.testnets.gno.land/r/g1clg66ctg04upf7tpaww5nmt0ymmuq0evm095h8/escrow/v1 |
| package is live | `gnokey query vm/qpkgmeta_json -data gno.land/r/g1clg66ctg04upf7tpaww5nmt0ymmuq0evm095h8/escrow/v1 -remote https://rpc.latest.testnets.gno.land:443` → `"status":"live"` |
| verdict page | https://gpas.onyx.testnets.gno.land (search the path above) |
| deploy height | 1,782,835 |

## 2. Two real deals moved real coins

`scripts/seed.sh` (in this repo) ran these five calls on the live realm:

| # | call | result |
| --- | --- | --- |
| 1 | `alice.Open(bob, carol, "Design work: landing page")` + 5 GNOT | deal #1 `held` |
| 2 | `alice.Release(1)` | 5 GNOT to bob, deal #1 `released` |
| 3 | `bob.Open(alice, carol, "Rush delivery of copy")` + 3 GNOT | deal #2 `held` |
| 4 | `alice.Dispute(2, "Copy arrived a day late")` | deal #2 `disputed` |
| 5 | `carol.Resolve(2, false, "Late: refunded in full")` | 3 GNOT back to bob, deal #2 `refunded` |

The package account (`g16hzpzetjs50s8evf26egqhn6w9648mnqf9lpjm`) reads empty once
both deals are closed: each call pays out inside the transaction that changes the
state, so the realm holds an open deal's amount and nothing else. Verify: the deal table on the realm page
shows both deals with their final states; the deal pages show who moved them and
when (`Opened` / `Closed` / `Note` fields).

## 3. The rules are tested, not asserted

```bash
gno lint .        # clean (the first deploy failed the approver because it imported fmt)
gno test .        # 9 tests, ok
```

What the nine cover: open-then-release with a real banker transfer; refund by the
seller; dispute then arbiter ruling both ways; a second release panics; a
stranger cannot touch a deal; a party cannot rule its own dispute; a release on a
frozen deal panics; memo cleaning keeps one markdown line; an unknown path
renders "Not found".

The checks live in `checkOpen` / `checkRelease` / `checkRefund` / `checkDispute` /
`checkResolve`, plain functions, because Gno cannot recover a cross-frame panic
inside a test — so a refusal is asserted by calling the rule directly, and the
crossing function calls the same rule before it moves anything.

## 4. What this build taught the next one

`gno test` and the chain's approver disagree: `fmt` is not a stdlib in this
release, `gno test` still resolved it, and the deploy sat `inert` looking
successful (`addpkg` printed `OK!`). The rule we now ship in `scripts/deploy.sh`:
run `gno lint .` before `addpkg`, and read `vm/qpkgmeta_json` after it — `OK!` is
not `live`.
