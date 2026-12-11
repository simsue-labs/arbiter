package escrow

import (
	"chain"
	"chain/banker"
	"testing"

	"gno.land/p/nt/testutils/v0"
)

var (
	alice = testutils.TestAddress("alice") // buyer
	bob   = testutils.TestAddress("bob")   // seller
	carol = testutils.TestAddress("carol") // arbiter
	dave  = testutils.TestAddress("dave")  // stranger
)

func fund(addr address, amount int64) {
	testing.IssueCoins(addr, chain.Coins{{Denom, amount}})
}

// lock moves amount from addr into the realm as an attached send would.
func lock(cur realm, addr address, amount int64) {
	fund(addr, amount)
	testing.SetRealm(testing.NewUserRealm(addr))
	coins := chain.Coins{{Denom, amount}}
	banker.NewBanker(banker.BankerTypeRealmSend, cur).SendCoins(
		addr,
		chain.PackageAddress("gno.land/r/simsue/escrow"),
		coins,
	)
	testing.SetOriginSend(coins)
}

// reset clears the realm's list between tests: gno keeps package state for the
// whole run, so one test's deals would otherwise be another's.
func reset() { deals = deals[:0] }

func bal(addr address) int64 {
	return banker.NewReadonlyBanker().GetCoins(addr).AmountOf(Denom)
}

// expectPanic must run as a defer of the frame that makes the call, the way
// RoundTab's suite does it: a panic inside a crossing call is not recoverable
// from the test frame, so the rule tests call the rule functions directly.
func expectPanic(t *testing.T, want string) {
	t.Helper()
	r := recover()
	if r == nil {
		t.Fatalf("expected panic %q, got none", want)
	}
	got := ""
	switch v := r.(type) {
	case string:
		got = v
	case error:
		got = v.Error()
	default:
		got = "non-string panic"
	}
	if !contains(got, want) {
		t.Fatalf("expected panic containing %q, got %q", want, got)
	}
}

func TestOpenLocksTheMoney(cur realm, t *testing.T) {
	reset()
	testing.SetRealm(testing.NewUserRealm(alice))
	lock(cross(cur), alice, 5_000_000)
	id := Open(cross(cur), bob.String(), carol.String(), "design work")
	if id != 1 || DealCount() != 1 {
		t.Fatalf("want deal 1, got %d (%d deals)", id, DealCount())
	}
	if bal(alice) != 0 {
		t.Fatalf("buyer should have sent the money, has %d", bal(alice))
	}
	d := getDeal(1)
	if d.Amount != 5_000_000 || d.State != Held || d.Buyer != alice || d.Seller != bob || d.Arbiter != carol {
		t.Fatalf("bad deal: %+v", d)
	}
	if !contains(Render(""), "design work") {
		t.Fatal("the new deal is not listed")
	}
}

func TestReleasePaysTheSeller(cur realm, t *testing.T) {
	reset()
	testing.SetRealm(testing.NewUserRealm(alice))
	lock(cross(cur), alice, 5_000_000)
	Open(cross(cur), bob.String(), carol.String(), "design work")
	Release(cross(cur), 1)
	if got := bal(bob); got != 5_000_000 {
		t.Fatalf("seller should hold 5 GNOT, has %d", got)
	}
	if getDeal(1).State != Released || getDeal(1).ClosedBy != alice {
		t.Fatalf("bad released deal: %+v", getDeal(1))
	}
}

func TestSellerRefunds(cur realm, t *testing.T) {
	reset()
	testing.SetRealm(testing.NewUserRealm(alice))
	lock(cross(cur), alice, 5_000_000)
	Open(cross(cur), bob.String(), carol.String(), "design work")

	testing.SetRealm(testing.NewUserRealm(bob))
	Refund(cross(cur), 1, "cannot deliver")
	if got := bal(alice); got != 5_000_000 {
		t.Fatalf("buyer should be made whole, has %d", got)
	}
	if getDeal(1).State != Refunded || getDeal(1).Note != "cannot deliver" {
		t.Fatalf("bad final deal: %+v", getDeal(1))
	}
}

func TestDisputeThenArbiterPaysTheSeller(cur realm, t *testing.T) {
	reset()
	testing.SetRealm(testing.NewUserRealm(alice))
	lock(cross(cur), alice, 5_000_000)
	Open(cross(cur), bob.String(), carol.String(), "design work")

	testing.SetRealm(testing.NewUserRealm(bob))
	Dispute(cross(cur), 1, "buyer went quiet")
	if getDeal(1).State != Disputed || getDeal(1).Reason != "buyer went quiet" {
		t.Fatalf("want a dispute, got %+v", getDeal(1))
	}

	testing.SetRealm(testing.NewUserRealm(carol))
	Resolve(cross(cur), 1, true, "work was delivered")
	if got := bal(bob); got != 5_000_000 {
		t.Fatalf("seller should hold 5 GNOT, has %d", got)
	}
	if getDeal(1).State != Released || getDeal(1).ClosedBy != carol {
		t.Fatalf("bad ruling: %+v", getDeal(1))
	}
}

func TestArbiterCanRefundADispute(cur realm, t *testing.T) {
	reset()
	testing.SetRealm(testing.NewUserRealm(alice))
	lock(cross(cur), alice, 2_000_000)
	Open(cross(cur), bob.String(), carol.String(), "logo")
	testing.SetRealm(testing.NewUserRealm(alice))
	Dispute(cross(cur), 1, "nothing was delivered")
	testing.SetRealm(testing.NewUserRealm(carol))
	Resolve(cross(cur), 1, false, "no evidence of delivery")
	if got := bal(alice); got != 2_000_000 {
		t.Fatalf("buyer should be refunded, has %d", got)
	}
}

// --- the rules, called directly so their panics stay in the test frame ---

func TestOpenRules(t *testing.T) {
	cases := []struct {
		name    string
		seller  string
		arbiter string
		memo    string
		amount  int64
		want    string
	}{
		{"no money", bob.String(), carol.String(), "x", 0, "attach the amount"},
		{"self seller", alice.String(), carol.String(), "x", 1_000_000, "same address"},
		{"arbiter is the seller", bob.String(), bob.String(), "x", 1_000_000, "third address"},
		{"empty memo", bob.String(), carol.String(), "   ", 1_000_000, "what the money is for"},
		{"bad address", "not-an-address", carol.String(), "x", 1_000_000, "invalid seller address"},
		{"too many deals", bob.String(), carol.String(), "x", 1_000_000, "too many deals"},
	}
	for _, c := range cases {
		soFar := 0
		if c.name == "too many deals" {
			soFar = MaxDeals
		}
		func() {
			defer expectPanic(t, c.want)
			checkOpen(alice, c.seller, c.arbiter, c.memo, c.amount, soFar)
		}()
	}
}

func TestRefundAndReleaseDoNotPayTwice(t *testing.T) {
	held := &Deal{ID: 1, Buyer: alice, Seller: bob, Arbiter: carol, Amount: 1_000_000, State: Held}
	released := &Deal{ID: 2, Buyer: alice, Seller: bob, Arbiter: carol, Amount: 1_000_000, State: Released}
	refunded := &Deal{ID: 3, Buyer: alice, Seller: bob, Arbiter: carol, Amount: 1_000_000, State: Refunded}

	func() {
		defer expectPanic(t, "only the buyer can release")
		checkRelease(held, bob)
	}()
	func() {
		defer expectPanic(t, "not open for release")
		checkRelease(released, alice)
	}()
	func() {
		defer expectPanic(t, "only the seller or the arbiter")
		checkRefund(held, dave)
	}()
	func() {
		defer expectPanic(t, "already refunded")
		checkRefund(refunded, bob)
	}()
	func() {
		defer expectPanic(t, "already released")
		checkRefund(released, carol)
	}()
	// The happy paths must not panic.
	checkRelease(held, alice)
	checkRefund(held, bob)
	checkRefund(held, carol)
}

func TestDisputeAndResolveRules(t *testing.T) {
	held := &Deal{ID: 1, Buyer: alice, Seller: bob, Arbiter: carol, Amount: 1_000_000, State: Held}
	disputed := &Deal{ID: 2, Buyer: alice, Seller: bob, Arbiter: carol, Amount: 1_000_000, State: Disputed}
	released := &Deal{ID: 3, Buyer: alice, Seller: bob, Arbiter: carol, Amount: 1_000_000, State: Released}

	func() {
		defer expectPanic(t, "only the buyer or the seller can dispute")
		checkDispute(held, dave, "mine")
	}()
	func() {
		defer expectPanic(t, "not open for dispute")
		checkDispute(disputed, alice, "again")
	}()
	func() {
		defer expectPanic(t, "say why you are disputing")
		checkDispute(held, alice, "  ")
	}()
	func() {
		defer expectPanic(t, "only the arbiter can resolve")
		checkResolve(disputed, bob, "I win")
	}()
	func() {
		defer expectPanic(t, "already released")
		checkResolve(released, carol, "too late")
	}()
	func() {
		defer expectPanic(t, "give a reason")
		checkResolve(disputed, carol, "")
	}()
	// A dispute can be closed from held too, and keeps the reason text clean.
	if got := checkDispute(held, bob, " bad | text "); got != "bad / text" {
		t.Fatalf("dispute reason not cleaned: %q", got)
	}
	if got := checkResolve(disputed, carol, "ruled"); got != "ruled" {
		t.Fatalf("resolve note: %q", got)
	}
}

func TestRenderShowsTheDeal(cur realm, t *testing.T) {
	reset()
	testing.SetRealm(testing.NewUserRealm(alice))
	lock(cross(cur), alice, 3_000_000)
	Open(cross(cur), bob.String(), carol.String(), "banner")
	page := Render("deal/1")
	if !contains(page, "Deal 1") || !contains(page, "3.000000 GNOT") {
		t.Fatalf("deal page is wrong: %s", page)
	}
	if !contains(Render("deal/9"), "Not found") {
		t.Fatal("missing deal should render not found")
	}
	if !contains(Render("nope"), "Not found") {
		t.Fatal("unknown path should render not found")
	}
}

func contains(hay string, needle string) bool {
	for i := 0; i+len(needle) <= len(hay); i++ {
		if hay[i:i+len(needle)] == needle {
			return true
		}
	}
	return false
}
