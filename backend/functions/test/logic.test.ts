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

test("hatched Wanderkin uploads are cleaned and checked", () => {
  const now = Date.UTC(2026, 11, 9);
  const ok = L.cleanKinUpload({ id: "3f2504e0-4f89-11d3-9a0c-0305e82c3301", species: "owlcat", hatchedAt: now - 1000, morph: "starlit", starSeed: "42", name: "Pip" }, now);
  assert.ok("kin" in ok);
  if ("kin" in ok) {
    assert.equal(ok.kin.id, "3F2504E0-4F89-11D3-9A0C-0305E82C3301");
    assert.equal(ok.kin.starSeed, "42");
    assert.equal(ok.kin.isFirstKin, false);
  }
  assert.deepEqual(L.cleanKinUpload({ id: "nope", species: "fox", hatchedAt: now }, now), { error: "bad-id" });
  assert.deepEqual(L.cleanKinUpload({ id: "3f2504e0-4f89-11d3-9a0c-0305e82c3301", species: "Fox!", hatchedAt: now }, now), { error: "bad-species" });
  assert.deepEqual(L.cleanKinUpload({ id: "3f2504e0-4f89-11d3-9a0c-0305e82c3301", species: "fox", hatchedAt: now + 3_600_000 }, now), { error: "bad-date" });
  const notStarlit = L.cleanKinUpload({ id: "3f2504e0-4f89-11d3-9a0c-0305e82c3301", species: "fox", hatchedAt: now, morph: "shadow", starSeed: "9" }, now);
  assert.ok("kin" in notStarlit && notStarlit.kin.starSeed === null);
});

test("one animal can only ever belong to one Wanderer", () => {
  assert.equal(L.registerDecision(undefined, "a", 0, 40), "new");
  assert.equal(L.registerDecision({ ownerUid: "a" }, "a", 5, 40), "rename");
  assert.equal(L.registerDecision({ ownerUid: "b" }, "a", 5, 40), "refuse-taken");
  assert.equal(L.registerDecision(undefined, "a", 40, 40), "refuse-cap");
  assert.equal(L.kinAllowance(0), 40);
  assert.equal(L.kinAllowance(25_500), 65);
});

test("default Wanderer names come from the friend code", () => {
  assert.equal(L.defaultWandererName("WK7Q-4MZP"), "Wanderer WK7Q");
});

test("trade windows never show who owns an animal", () => {
  const v = L.publicKin("K1", { ownerUid: "secret", species: "fox", name: null, tradeCount: 2 });
  assert.deepEqual(v, { id: "K1", species: "fox", tradeCount: 2 });
});

test("names are only ever two preset words", () => {
  assert.equal(L.cleanWandererName("Mossy", "Fern"), "Mossy Fern");
  assert.equal(L.cleanWandererName("Mossy", "<script>"), null);
  assert.equal(L.cleanWandererName("mossy", "Fern"), null);
  assert.equal(L.cleanWandererName(3, "Fern"), null);
});

test("daily step cap", () => {
  assert.equal(L.dailyStepCap(10_000, 0), 10_000);
  assert.equal(L.dailyStepCap(10_000, 55_000), 5_000);
  assert.equal(L.dailyStepCap(10_000, 70_000), 0);
});

test("new animal budget: unlimited in the first hour online, then 25 a day", () => {
  const h = 3_600_000;
  assert.equal(L.newKinBudget(10 * h, undefined, 0) > 1000, true);
  assert.equal(L.newKinBudget(10 * h, 10 * h - 60_000, 50) > 1000, true);
  assert.equal(L.newKinBudget(10 * h, 0, 20), 5);
  assert.equal(L.newKinBudget(10 * h, 0, 30), 0);
});

test("implausible animals are refused", () => {
  assert.equal(L.implausibleKin({ id: "x", species: "phoenix", hatchedAt: 0, fromEgg: "gift" }, L.MYTHICS), "mythic-not-from-pairing");
  assert.equal(L.implausibleKin({ id: "x", species: "phoenix", hatchedAt: 0, fromEgg: "pairing" }, L.MYTHICS), null);
  assert.equal(L.implausibleKin({ id: "x", species: "fox", hatchedAt: 0, morph: "starlit" }, L.MYTHICS), "starlit-without-stars");
});

test("elder merge: four of one species you own, First Kin can only be the keeper", () => {
  const k = (over: Partial<L.KinDoc> = {}): L.KinDoc => ({ ownerUid: "u", species: "fox", ...over });
  const others = (docs: (L.KinDoc | undefined)[]) => docs.map((doc, i) => ({ id: `o${i}`, doc }));
  assert.equal(L.elderMergeProblem("k", k({ isFirstKin: true }), others([k(), k(), k()]), "u"), null);
  assert.equal(L.elderMergeProblem("k", k(), others([k(), k()]), "u"), "need-four");
  assert.equal(L.elderMergeProblem("k", k(), [{ id: "k", doc: k() }, ...others([k(), k()])], "u"), "need-four");
  assert.equal(L.elderMergeProblem("k", k(), others([k(), k({ ownerUid: "x" }), k()]), "u"), "not-owned");
  assert.equal(L.elderMergeProblem("k", k(), others([k(), undefined, k()]), "u"), "not-owned");
  assert.equal(L.elderMergeProblem("k", k(), others([k(), k({ mergedInto: "z" }), k()]), "u"), "not-owned");
  assert.equal(L.elderMergeProblem("k", k(), others([k(), k({ species: "cat" }), k()]), "u"), "mixed-species");
  assert.equal(L.elderMergeProblem("k", k({ isElder: true }), others([k(), k(), k()]), "u"), "already-elder");
  assert.equal(L.elderMergeProblem("k", k(), others([k({ isFirstKin: true }), k(), k()]), "u"), "first-kin-must-be-keeper");
  assert.equal(L.elderMergeProblem("k", k(), others([k(), k({ busy: true }), k()]), "u"), "busy");
});

test("firsts and migration helpers", () => {
  assert.equal(L.firstKey({ species: "fox" }), "fox_normal");
  assert.equal(L.firstKey({ species: "fox", morph: "starlit" }), "fox_starlit");
  assert.equal(L.firstKey({ species: "fox", morph: "weird" }), "fox_normal");
  assert.equal(L.migrationMonth(Date.UTC(2026, 11, 31, 23, 59)), "2026-12");
  assert.equal(L.migrationMonth(Date.UTC(2027, 0, 1)), "2027-01");
  const s = L.migrationShard("abc");
  assert.ok(s >= 0 && s < L.MIGRATION_SHARDS);
  assert.equal(L.migrationShard("abc"), s);
});
