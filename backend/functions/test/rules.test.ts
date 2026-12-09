// Edge cases for the server rules (Dec 9 2026). The basics are in logic.test.ts.
import { test } from "node:test";
import assert from "node:assert/strict";
import * as L from "../src/logic";

const HOUR = 3_600_000;
const ID = "3f2504e0-4f89-11d3-9a0c-0305e82c3301";

test("steps: junk numbers are worth nothing, fractions round down, one sync is capped", () => {
  assert.equal(L.acceptSteps(Number.NaN, 0, HOUR), 0);
  assert.equal(L.acceptSteps(Number.POSITIVE_INFINITY, 0, HOUR), 0);
  assert.equal(L.acceptSteps(99.9, 0, HOUR), 99);
  assert.equal(L.acceptSteps(500_000, 0, 7 * HOUR), L.MAX_STEPS_PER_SYNC);
  assert.equal(L.acceptSteps(100, HOUR, HOUR), 0, "no time passed");
  assert.equal(L.acceptSteps(20_000, 0, HOUR / 2), 7_500, "half an hour at most 7,500");
});

test("daily cap never goes negative and never pays twice", () => {
  assert.equal(L.dailyStepCap(10_000, -50), 10_000);
  assert.equal(L.dailyStepCap(10_000, L.MAX_STEPS_PER_DAY), 0);
  assert.equal(L.dailyStepCap(10_000, L.MAX_STEPS_PER_DAY + 5), 0);
  assert.equal(L.dailyStepCap(-5, 0), 0);
});

test("party bonus clamps the party size and the daily allowance", () => {
  assert.deepEqual(L.partyBonus(1_000, 50, 0), { bonus: 1_000, used: 1_000 }, "more than 6 counts as 6 (double)");
  assert.deepEqual(L.partyBonus(1_000, 0, 0), { bonus: 0, used: 0 });
  assert.deepEqual(L.partyBonus(1_000, 3, 15_000), { bonus: 0, used: 15_000 }, "allowance used up");
  assert.deepEqual(L.partyBonus(-10, 3, 0), { bonus: 0, used: 0 });
});

test("trade offers: duplicates removed, at most 4 a side, no-op changes keep confirmations", () => {
  let t = L.newTrade("a", "b");
  t = L.setOffer(t, "a", ["k1", "k1", "k2", "k3", "k4", "k5"]);
  assert.deepEqual(t.offers.a, ["k1", "k2", "k3", "k4"]);
  t = L.setOffer(t, "b", ["x"]);
  t = L.confirm(t, "a", t.revision);
  const same = L.setOffer(t, "a", ["k1", "k2", "k3", "k4"]);
  assert.equal(same, t, "re-sending the same offer changes nothing");
  assert.throws(() => L.setOffer(t, "intruder", ["z"]), /not-allowed/);
  assert.throws(() => L.confirm(t, "intruder", t.revision), /not-allowed/);
  assert.throws(() => L.setOffer({ ...t, status: "done" }, "a", []), /not-allowed/);
  assert.throws(() => L.confirm({ ...t, status: "cancelled" }, "a", t.revision), /not-allowed/);
});

test("an empty trade can't be confirmed; a gift (one side empty) can", () => {
  const t = L.newTrade("a", "b");
  assert.throws(() => L.confirm(t, "a", 0), /empty/);
  let gift = L.setOffer(t, "a", ["k1"]);
  gift = L.confirm(gift, "a", gift.revision);
  gift = L.confirm(gift, "b", gift.revision);
  assert.ok(L.isComplete(gift));
  assert.ok(!L.isComplete({ ...gift, status: "cancelled" }));
});

test("what can't be traded, and transfer doesn't change the original", () => {
  assert.equal(L.untradeableReason({ ownerUid: "a", isBuddy: true, isFirstKin: true }, "a"), "buddy");
  assert.equal(L.untradeableReason({ ownerUid: "a", isFirstKin: true }, "a"), "first-kin");
  assert.equal(L.untradeableReason({ ownerUid: "a", busy: true }, "a"), "busy");
  assert.equal(L.untradeableReason({ ownerUid: "", mergedInto: "K" }, "a"), "not-owned", "joined an Elder");
  const k: L.KinDoc = { ownerUid: "a", history: [{ kind: "hatched", date: 1, wanderer: "Pip" }] };
  const moved = L.transfer(k, "b", "Mossy Fern", 5);
  assert.equal(k.history!.length, 1);
  assert.equal(moved.history!.length, 2);
  assert.equal(moved.tradeCount, 1);
  assert.equal(L.transfer(moved, "a", "Pip", 6).tradeCount, 2);
});

test("friend codes: forgiving input, strict check character, generated codes always valid", () => {
  let seed = 7;
  const rand = () => ((seed = (seed * 16807) % 2147483647) / 2147483647);
  for (let i = 0; i < 200; i++) {
    const code = L.generateFriendCode(rand);
    assert.equal(L.normalizeFriendCode(code), code);
    assert.equal(L.normalizeFriendCode(code.toLowerCase().replace("-", " ")), code);
    // Changing the check character breaks it.
    const last = code.slice(-1);
    const wrong = code.slice(0, -1) + (last === "2" ? "3" : "2");
    assert.equal(L.normalizeFriendCode(wrong), null);
  }
  assert.equal(L.normalizeFriendCode(""), null);
  assert.equal(L.normalizeFriendCode("ABCD-EFGH-IJ"), null);
});

test("uploads: names trimmed to 24, unknown morph dropped, parents filtered, coat kept", () => {
  const now = Date.UTC(2026, 11, 9);
  const r = L.cleanKinUpload({ id: ID, species: "owlcat", hatchedAt: now, name: "x".repeat(40), morph: "rainbow",
    parentSpecies: ["owl", "CAT!", "cat", "fox"], coat: "tabby", carried: "glitter", fromEgg: "pairing" }, now);
  assert.ok("kin" in r);
  if ("kin" in r) {
    assert.equal(r.kin.name!.length, 24);
    assert.equal(r.kin.morph, null);
    assert.deepEqual(r.kin.parentSpecies, ["owl", "cat"]);
    assert.equal(r.kin.carried, null);
    assert.equal(r.kin.coat, "tabby");
  }
  assert.deepEqual(L.cleanKinUpload({ id: ID, species: "fox", hatchedAt: Date.UTC(2025, 5, 1) }, now), { error: "bad-date" });
  assert.deepEqual(L.cleanKinUpload(null as unknown as L.KinUpload, now), { error: "bad-kin" });
});

test("new-animal budget switches on exactly one hour after the first registration", () => {
  const t0 = Date.UTC(2026, 11, 9);
  assert.equal(L.newKinBudget(t0 + L.MIGRATION_WINDOW_MS - 1, t0, 500), Number.MAX_SAFE_INTEGER);
  assert.equal(L.newKinBudget(t0 + L.MIGRATION_WINDOW_MS, t0, 3), L.MAX_NEW_KIN_PER_DAY - 3);
  assert.equal(L.newKinBudget(t0 + L.MIGRATION_WINDOW_MS, t0, 99), 0);
});

test("mythics from pairing eggs are fine; days are UTC", () => {
  assert.equal(L.implausibleKin({ id: ID, species: "phoenix", hatchedAt: 0, fromEgg: "pairing" }, L.MYTHICS), null);
  assert.equal(L.implausibleKin({ id: ID, species: "phoenix", hatchedAt: 0, fromEgg: "gift" }, L.MYTHICS), "mythic-not-from-pairing");
  assert.equal(L.utcDay(Date.UTC(2026, 11, 9, 23, 59, 59)), "2026-12-09");
  assert.equal(L.utcDay(Date.UTC(2026, 11, 10, 0, 0, 0)), "2026-12-10");
});

test("allowance and public trade view", () => {
  assert.equal(L.kinAllowance(-500), L.KIN_FREE_ALLOWANCE);
  const pub = L.publicKin("K1", { ownerUid: "secret", species: "fox", name: null, busy: true, isBuddy: true, history: [] });
  assert.deepEqual(Object.keys(pub).sort(), ["history", "id", "species"]);
});

test("world firsts and migration shards are stable", () => {
  assert.equal(L.firstKey({ species: "fox", morph: null }), "fox_normal");
  const counts = new Array(L.MIGRATION_SHARDS).fill(0);
  for (let i = 0; i < 1_000; i++) counts[L.migrationShard(`user-${i}`)]++;
  assert.ok(counts.every((c) => c > 50), "players spread over every shard");
});
