import { test } from "node:test";
import assert from "node:assert/strict";
import * as L from "../src/logic";

test("steps are clamped to what's humanly possible", () => {
  const hour = 3_600_000;
  assert.equal(L.acceptSteps(5_000, 0, hour), 5_000);
  assert.equal(L.acceptSteps(50_000, 0, hour), 15_000);
  assert.equal(L.acceptSteps(500_000, 0, 48 * hour), 100_000);
  assert.equal(L.acceptSteps(-3, 0, hour), 0);
  assert.equal(L.acceptSteps(10, hour, 0), 0);
});

test("party bonus matches the app", () => {
  assert.deepEqual(L.partyBonus(1_000, 6, 0), { bonus: 1_000, used: 1_000 });
  assert.deepEqual(L.partyBonus(5_000, 2, 12_000), { bonus: 600, used: 15_000 });
  assert.deepEqual(L.partyBonus(1_000, 1, 0), { bonus: 0, used: 0 });
});

test("any change resets both confirmations; stale confirms are refused", () => {
  let t = L.newTrade("a", "b");
  t = L.setOffer(t, "a", ["k1"]);
  t = L.setOffer(t, "b", ["k2"]);
  t = L.confirm(t, "a", t.revision);
  const seen = t.revision;
  t = L.setOffer(t, "b", ["k3"]);
  assert.equal(t.confirmed.a, null);
  assert.throws(() => L.confirm(t, "b", seen), /stale/);
  t = L.confirm(t, "a", t.revision);
  t = L.confirm(t, "b", t.revision);
  assert.ok(L.isComplete(t));
  assert.throws(() => L.setOffer(t, "c", []), /not-allowed/);
});

test("transfer moves owner and grows history", () => {
  const k: L.KinDoc = { ownerUid: "a", isFirstKin: true, history: [] };
  assert.equal(L.untradeableReason(k, "a"), "first-kin");
  const moved = L.transfer({ ownerUid: "a" }, "b", "Sam", 1);
  assert.equal(moved.ownerUid, "b");
  assert.equal(moved.history?.length, 1);
  assert.equal(moved.tradeCount, 1);
});

test("friend codes match the app's format", () => {
  for (let i = 0; i < 100; i++) {
    const c = L.generateFriendCode();
    assert.equal(L.normalizeFriendCode(c), c);
    assert.equal(L.normalizeFriendCode(c.toLowerCase().replace("-", " ")), c);
  }
  assert.equal(L.normalizeFriendCode("WK7Q-4MZP-X"), null);
});
