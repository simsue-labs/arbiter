# GnoEscrow — two-party escrow with a named arbiter, on Gno.land

A buyer locks GNOT against a memo and a seller. The buyer releases it, the seller
hands it back, and either of them can open a dispute that only the arbiter named
at opening can close. Every state change pays out **in the same transaction**, so
the realm never holds anybody's money and there is no balance to lose.

Built for **Gnome Tavern** (Gno.land hackathon). MIT.

## Live on Onyx testnet

| what | where |
| --- | --- |
| realm | `gno.land/r/g1clg66ctg04upf7tpaww5nmt0ymmuq0evm095h8/escrow` |
| web | https://latest.testnets.gno.land/r/g1clg66ctg04upf7tpaww5nmt0ymmuq0evm095h8/escrow |
| deploy tx | height 1782678, gas 15,706,752 (chain `onyx-1`) |
| package status | `vm/qpkgmeta_json` → `status` `inert` → `live` once the approver enables it |

Onyx runs with `vm:p:code_submission_policy = "inert"`: `addpkg` returns `OK!`
and `success:true` immediately, but the package is parked until a package
approver enables it. `vm/qpkgmeta_json` is the query that says where yours
stands (`inert` / `live` / `absent`); https://gpas.onyx.testnets.gno.land lists
the verdict. A deploy that prints `OK!` and still does not render is therefore
normal on this network, not a failed transaction.

## The calls

| call | who | what happens |
| --- | --- | --- |
| `Open(seller, arbiter, memo)` + attached ugnot | buyer | creates a deal in `held`, returns its id |
| `Release(id)` | buyer | pays the seller, state `released` |
| `Refund(id, note)` | seller or arbiter | returns the money to the buyer, state `refunded` |
| `Dispute(id, reason)` | buyer or seller | freezes the deal in `disputed` |
| `Resolve(id, toSeller, note)` | arbiter only | rules: pays the seller or refunds the buyer |

`Render("/")` lists every deal; `Render("deal/<id>")` is the deal page with the
exact call each side can make next.

## Why the rules are testable

The crossing functions in `escrow.gno` only read the caller, the attached coins
and the arguments; every check lives in a plain function (`checkOpen`,
`checkRelease`, `checkRefund`, `checkDispute`, `checkResolve`) that can be called
directly from a test, so a refusal is asserted without a cross-frame `panic`
(which Gno cannot recover inside a test). The suite covers the happy paths with
real banker transfers, a second release, a stranger touching a deal, a party
trying to rule its own dispute, and the text cleaning that keeps a memo on one
markdown line.

```bash
export GNOROOT=/path/to/gno   # gnolang/gno v1.8.1
gno test .                    # 9 tests, ok
```

## Deploy

```bash
export GNOKEY_PASS=…          # keyring passphrase for the key below
./scripts/deploy.sh           # key `deploy`, path gno.land/r/<your-g1-addr>/escrow
```

`scripts/deploy.sh` stages the package without `*_test.gno`, writes the
`gnomod.toml` module line to the exact path being deployed (the chain stores the
module path, and a mismatch is a silent way to lose a deploy), and prints the
`vm/qpkgmeta_json` command that tells you whether the package went live.

## Files

| file | what |
| --- | --- |
| `escrow.gno` | state, rules, and the five crossing functions |
| `render.gno` | `/` list and `deal/<id>` page |
| `escrow_test.gno` | 9 tests, real banker transfers |
| `gnomod.toml` | module path (must equal the deployed package path) |
| `scripts/deploy.sh` | stage + `addpkg` + status check |
