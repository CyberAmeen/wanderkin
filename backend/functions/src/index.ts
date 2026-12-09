// Wanderkin Cloud Functions (Firebase, Amin's pick Dec 8 2026).
// Every change to owned things goes through here; Firestore rules block direct client writes.
import { initializeApp } from "firebase-admin/app";
import { FieldValue, getFirestore } from "firebase-admin/firestore";
import { getAuth } from "firebase-admin/auth";
import { HttpsError, onCall, CallableRequest } from "firebase-functions/v2/https";
import * as L from "./logic";

initializeApp();
const db = getFirestore();

function uidOf(req: CallableRequest): string {
  if (!req.auth) throw new HttpsError("unauthenticated", "Sign in first.");
  return req.auth.uid;
}

/** Steps since the last sync. The server clamps impossible jumps and keeps the totals. */
export const syncSteps = onCall(async (req) => {
  const uid = uidOf(req);
  const { steps, from, to, partySize } = req.data as { steps: number; from: number; to: number; partySize?: number };
  const ref = db.doc(`users/${uid}`);
  return db.runTransaction(async (tx) => {
    const user = (await tx.get(ref)).data() ?? {};
    const since = Math.max(from, user.stepsThrough ?? 0);
    const day = L.utcDay(Math.min(to, Date.now()));
    const month = L.migrationMonth(Date.now());
    const today = user.stepDay === day ? user.stepsToday ?? 0 : 0;
    const accepted = L.dailyStepCap(L.acceptSteps(steps, since, Math.min(to, Date.now())), today);
    const used = user.partyDay === day ? user.partyUsed ?? 0 : 0;
    const party = L.partyBonus(accepted, partySize ?? 1, used);
    tx.set(ref, {
      stepsThrough: Math.max(user.stepsThrough ?? 0, to),
      totalSteps: FieldValue.increment(accepted),
      wallet: FieldValue.increment(accepted + party.bonus),
      partyDay: day,
      partyUsed: party.used,
      stepDay: day,
      stepsToday: today + accepted,
      // This month's Great Migration share.
      ...(accepted > 0 ? { migration: { [month]: FieldValue.increment(accepted) } } : {}),
    }, { merge: true });
    if (accepted > 0) {
      tx.set(db.doc(`migration/${month}/shards/${L.migrationShard(uid)}`), { steps: FieldValue.increment(accepted) }, { merge: true });
    }
    return { accepted, bonus: party.bonus };
  });
});

/**
 * Your friend code, made on first use and reserved so it's unique. The app may pass the code it already showed
 * offline (`preferred`); it's kept if nobody else has it, so codes shared before signing in keep working.
 */
export const myFriendCode = onCall(async (req) => {
  const uid = uidOf(req);
  const userRef = db.doc(`users/${uid}`);
  const me = (await userRef.get()).data() ?? {};
  const existing = me.friendCode;
  if (existing) return { code: existing, name: me.name ?? L.defaultWandererName(existing) };
  const preferred = L.normalizeFriendCode(String(req.data?.preferred ?? ""));
  const tries = [...(preferred ? [preferred] : []), ...Array.from({ length: 5 }, () => L.generateFriendCode())];
  for (const code of tries) {
    try {
      await db.runTransaction(async (tx) => {
        const codeRef = db.doc(`friendCodes/${code}`);
        if ((await tx.get(codeRef)).exists) throw new Error("taken");
        tx.set(codeRef, { uid });
        tx.set(userRef, { friendCode: code, ...(me.name ? {} : { name: L.defaultWandererName(code) }) }, { merge: true });
      });
      return { code, name: me.name ?? L.defaultWandererName(code) };
    } catch { /* taken: try another */ }
  }
  throw new HttpsError("resource-exhausted", "Couldn't make a code, try again.");
});

export const addFriend = onCall(async (req) => {
  const uid = uidOf(req);
  const code = L.normalizeFriendCode(String(req.data?.code ?? ""));
  if (!code) throw new HttpsError("invalid-argument", "That code doesn't look right.");
  const owner = (await db.doc(`friendCodes/${code}`).get()).data()?.uid as string | undefined;
  if (!owner) throw new HttpsError("not-found", "No Wanderer has that code.");
  if (owner === uid) throw new HttpsError("invalid-argument", "That's your own code!");
  const friends = await db.collection(`users/${uid}/friends`).count().get();
  if (friends.data().count >= L.MAX_FRIENDS) throw new HttpsError("resource-exhausted", "Your friend list is full.");
  const me = (await db.doc(`users/${uid}`).get()).data() ?? {};
  const them = (await db.doc(`users/${owner}`).get()).data() ?? {};
  const now = Date.now();
  const batch = db.batch();
  batch.set(db.doc(`users/${uid}/friends/${owner}`), { since: now, code, name: them.name ?? L.defaultWandererName(code) });
  if (me.friendCode) {
    batch.set(db.doc(`users/${owner}/friends/${uid}`), { since: now, code: me.friendCode, name: me.name ?? L.defaultWandererName(me.friendCode) });
  }
  await batch.commit();
  return { uid: owner, code, name: them.name ?? L.defaultWandererName(code) };
});

/** Your friends (both directions are written when either side adds the other). */
export const myFriends = onCall(async (req) => {
  const uid = uidOf(req);
  const snap = await db.collection(`users/${uid}/friends`).orderBy("since").limit(L.MAX_FRIENDS).get();
  // Names can change, so read each friend's current one.
  const users = snap.docs.length ? await db.getAll(...snap.docs.map((d) => db.doc(`users/${d.id}`))) : [];
  const live = new Map(users.map((u) => [u.id, u.get("name") as string | undefined]));
  return { friends: snap.docs.map((d) => ({ uid: d.id, code: d.get("code") ?? "", name: live.get(d.id) ?? d.get("name") ?? "A Wanderer", since: d.get("since") ?? 0 })) };
});

export const removeFriend = onCall(async (req) => {
  const uid = uidOf(req);
  const other = String(req.data?.uid ?? "");
  if (!other) throw new HttpsError("invalid-argument", "Who?");
  const batch = db.batch();
  batch.delete(db.doc(`users/${uid}/friends/${other}`));
  batch.delete(db.doc(`users/${other}/friends/${uid}`));
  await batch.commit();
  return { ok: true };
});

/** Open a trade window with another Wanderer. */
export const tradeOpen = onCall(async (req) => {
  const uid = uidOf(req);
  const partner = String(req.data?.partnerUid ?? "");
  if (!partner || partner === uid) throw new HttpsError("invalid-argument", "Pick someone to trade with.");
  // Until there's matchmaking, trades are between friends; and only a few open at once (no spam).
  if (!(await db.doc(`users/${uid}/friends/${partner}`).get()).exists) throw new HttpsError("permission-denied", "You can trade with friends.");
  const mine = await db.collection("trades").where("players", "array-contains", uid).limit(50).get();
  if (mine.docs.filter((d) => d.get("status") === "open").length >= L.MAX_OPEN_TRADES) {
    throw new HttpsError("resource-exhausted", "Finish or cancel an open trade first.");
  }
  const ref = db.collection("trades").doc();
  await ref.set({ ...L.newTrade(uid, partner), messages: [], createdAt: Date.now() });
  return { tradeId: ref.id };
});

async function updateTrade(tradeId: string, fn: (t: L.TradeState & { messages: unknown[] }) => object) {
  const ref = db.doc(`trades/${tradeId}`);
  await db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (!snap.exists) throw new HttpsError("not-found", "That trade is gone.");
    try {
      tx.set(ref, fn(snap.data() as L.TradeState & { messages: unknown[] }), { merge: true });
    } catch (e) {
      throw new HttpsError("failed-precondition", (e as Error).message);
    }
  });
}

export const tradeSetOffer = onCall(async (req) => {
  const uid = uidOf(req);
  const { tradeId, kinIds } = req.data as { tradeId: string; kinIds: string[] };
  // Only your own, tradeable animals can go in.
  for (const id of kinIds.slice(0, L.MAX_PER_SIDE)) {
    const k = (await db.doc(`kin/${id}`).get()).data() as L.KinDoc | undefined;
    const why = k ? L.untradeableReason(k, uid) : "not-owned";
    if (why) throw new HttpsError("failed-precondition", why);
  }
  await updateTrade(tradeId, (t) => L.setOffer(t, uid, kinIds));
  return { ok: true };
});

export const tradeSay = onCall(async (req) => {
  const uid = uidOf(req);
  const { tradeId, preset } = req.data as { tradeId: string; preset: L.Preset };
  if (!L.PRESETS.includes(preset)) throw new HttpsError("invalid-argument", "Preset messages only.");
  await updateTrade(tradeId, (t) => {
    if (!t.players.includes(uid)) throw new Error("not-allowed");
    return { messages: [...(t.messages ?? []), { uid, preset, at: Date.now() }].slice(-50) };
  });
  return { ok: true };
});

/** Confirm the revision you saw. When both have confirmed, the swap happens in one transaction. */
export const tradeConfirm = onCall(async (req) => {
  const uid = uidOf(req);
  const { tradeId, revision } = req.data as { tradeId: string; revision: number };
  const ref = db.doc(`trades/${tradeId}`);
  return db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (!snap.exists) throw new HttpsError("not-found", "That trade is gone.");
    let t: L.TradeState;
    try { t = L.confirm(snap.data() as L.TradeState, uid, revision); } catch (e) {
      throw new HttpsError("failed-precondition", (e as Error).message);
    }
    if (!L.isComplete(t)) { tx.set(ref, t, { merge: true }); return { done: false }; }
    // Both confirmed: re-check every animal, then swap owners.
    const [a, b] = t.players;
    const names: Record<string, string> = {};
    for (const p of t.players) names[p] = (await tx.get(db.doc(`users/${p}`))).data()?.name ?? "A Wanderer";
    const moves: { ref: FirebaseFirestore.DocumentReference; doc: L.KinDoc; to: string }[] = [];
    for (const [from, to] of [[a, b], [b, a]] as const) {
      for (const id of t.offers[from]) {
        const kref = db.doc(`kin/${id}`);
        const k = (await tx.get(kref)).data() as L.KinDoc | undefined;
        const why = k ? L.untradeableReason(k, from) : "not-owned";
        if (why || !k) throw new HttpsError("failed-precondition", why ?? "not-owned");
        moves.push({ ref: kref, doc: k, to });
      }
    }
    const now = Date.now();
    for (const m of moves) tx.set(m.ref, L.transfer(m.doc, m.to, names[m.to], now));
    // Keep each Wanderer's animal count right for the registration cap.
    for (const p of t.players) {
      const delta = moves.filter((m) => m.to === p).length - moves.filter((m) => m.doc.ownerUid === p).length;
      if (delta !== 0) tx.set(db.doc(`users/${p}`), { kinCount: FieldValue.increment(delta) }, { merge: true });
    }
    tx.set(ref, { ...t, status: "done", doneAt: now }, { merge: true });
    return { done: true };
  });
});

export const tradeCancel = onCall(async (req) => {
  const uid = uidOf(req);
  await updateTrade(String(req.data?.tradeId), (t) => {
    if (!t.players.includes(uid)) throw new Error("not-allowed");
    return { status: t.status === "open" ? "cancelled" : t.status };
  });
  return { ok: true };
});

/**
 * Register hatched Wanderkin with the server (up to 50 per call). Each animal's id becomes its document id, so it
 * can't be duplicated or claimed by anyone else. Re-sending an animal you own only updates its name.
 * Returns which ids are now yours and which were refused (with a reason).
 */
export const registerKin = onCall(async (req) => {
  const uid = uidOf(req);
  const uploads = (Array.isArray(req.data?.kin) ? req.data.kin : []).slice(0, 50) as L.KinUpload[];
  const now = Date.now();
  const userRef = db.doc(`users/${uid}`);
  return db.runTransaction(async (tx) => {
    const user = (await tx.get(userRef)).data() ?? {};
    const cleaned = uploads.map((u) => L.cleanKinUpload(u, now));
    const refs = cleaned.map((c) => ("kin" in c ? db.doc(`kin/${c.kin.id}`) : null));
    const existing = await Promise.all(refs.map((r) => (r ? tx.get(r) : Promise.resolve(null))));
    // First Discoverer: which species versions nobody has claimed yet (all reads before any write).
    const keys = [...new Set(cleaned.flatMap((c, i) => ("kin" in c && !existing[i]?.exists ? [L.firstKey(c.kin)] : [])))];
    const firstSnaps = await Promise.all(keys.map((k) => tx.get(db.doc(`firsts/${k}`))));
    const unclaimed = new Set(keys.filter((_, i) => !firstSnaps[i].exists));
    const claims: Record<string, { name: string; uid: string; kinId: string; at: number }> = {};
    let owned: number = user.kinCount ?? 0;
    let firstKinId: string | undefined = user.firstKinId;
    const allowance = L.kinAllowance(user.totalSteps ?? 0);
    const day = L.utcDay(now);
    let registeredToday: number = user.kinDay === day ? user.kinToday ?? 0 : 0;
    const firstRegisteredAt: number | undefined = user.firstRegisteredAt;
    let budget = L.newKinBudget(now, firstRegisteredAt, registeredToday);
    const wanderer: string = user.name ?? "A Wanderer";
    const accepted: string[] = [];
    const refused: { id: string; reason: string }[] = [];
    cleaned.forEach((c, i) => {
      if ("error" in c) { refused.push({ id: String(uploads[i]?.id ?? ""), reason: c.error }); return; }
      const k = c.kin;
      const before = existing[i]?.exists ? (existing[i]!.data() as L.KinDoc) : undefined;
      const decision = L.registerDecision(before, uid, owned, allowance);
      if (decision === "refuse-taken" || decision === "refuse-cap") { refused.push({ id: k.id, reason: decision }); return; }
      if (decision === "new") {
        const odd = L.implausibleKin(k, L.MYTHICS);
        if (odd) { refused.push({ id: k.id, reason: odd }); return; }
        if (budget <= 0) { refused.push({ id: k.id, reason: "refuse-daily" }); return; }
        budget -= 1;
        registeredToday += 1;
      }
      if (decision === "rename") {
        tx.set(refs[i]!, { name: k.name ?? null }, { merge: true });
      } else {
        const first = k.isFirstKin === true && !firstKinId;
        if (first) firstKinId = k.id;
        const fk = L.firstKey(k);
        const discoverer = unclaimed.has(fk);
        if (discoverer) {
          unclaimed.delete(fk);
          claims[fk] = { name: wanderer, uid, kinId: k.id, at: now };
          tx.set(db.doc(`firsts/${fk}`), claims[fk]);
        }
        tx.set(refs[i]!, {
          ...k,
          isFirstKin: first,
          ownerUid: uid,
          registeredAt: now,
          history: [{ kind: "hatched", date: k.hatchedAt, wanderer }],
          tradeCount: 0,
          ...(discoverer ? { firstDiscoverer: true } : {}),
        });
        owned += 1;
      }
      accepted.push(k.id);
    });
    tx.set(userRef, {
      kinCount: owned, ...(firstKinId ? { firstKinId } : {}), lastSeen: now,
      kinDay: day, kinToday: registeredToday, firstRegisteredAt: firstRegisteredAt ?? now,
    }, { merge: true });
    if (Object.keys(claims).length) {
      // One summary document holds every first, so the app reads them all in one go.
      const pub = Object.fromEntries(Object.entries(claims).map(([key, c]) => [key, { name: c.name, at: c.at }]));
      tx.set(db.doc("meta/firsts"), { firsts: pub, updatedAt: now }, { merge: true });
    }
    return { accepted, refused, firsts: Object.keys(claims) };
  });
});

/** Everything a trade window needs: both offers (as full animal snapshots), confirmations, messages and names. */
export const tradeView = onCall(async (req) => {
  const uid = uidOf(req);
  const tradeId = String(req.data?.tradeId ?? "");
  const snap = await db.doc(`trades/${tradeId}`).get();
  if (!snap.exists) throw new HttpsError("not-found", "That trade is gone.");
  const t = snap.data() as L.TradeState & { messages?: unknown[] };
  if (!t.players.includes(uid)) throw new HttpsError("permission-denied", "Not your trade.");
  const ids = [...new Set(t.players.flatMap((p) => t.offers[p] ?? []))];
  const kinSnaps = ids.length ? await db.getAll(...ids.map((id) => db.doc(`kin/${id}`))) : [];
  const kin: Record<string, unknown> = {};
  for (const k of kinSnaps) if (k.exists) kin[k.id] = L.publicKin(k.id, k.data() ?? {});
  const names: Record<string, string> = {};
  for (const p of t.players) names[p] = (await db.doc(`users/${p}`).get()).data()?.name ?? "A Wanderer";
  return { tradeId, players: t.players, offers: t.offers, revision: t.revision, confirmed: t.confirmed,
    status: t.status, messages: t.messages ?? [], names, kin };
});

/** Open trades you're part of (so a friend's invite shows up). */
export const myTrades = onCall(async (req) => {
  const uid = uidOf(req);
  const snap = await db.collection("trades").where("players", "array-contains", uid).limit(50).get();
  // Open ones (invites), plus finished ones so a phone that was closed when the swap happened can catch up.
  const open = snap.docs.filter((d) => d.get("status") === "open" || d.get("status") === "done");
  const out = [];
  for (const d of open) {
    const other = (d.get("players") as string[]).find((p) => p !== uid) ?? "";
    const name = (await db.doc(`users/${other}`).get()).data()?.name ?? "A Wanderer";
    out.push({ tradeId: d.id, partnerUid: other, partnerName: name, createdAt: d.get("createdAt") ?? 0, startedByMe: (d.get("players") as string[])[0] === uid, status: d.get("status") });
  }
  return { trades: out };
});

/** Pick your Wanderer name: one preset adjective + one preset nature word (no typing, safe for kids). */
export const setName = onCall(async (req) => {
  const uid = uidOf(req);
  const name = L.cleanWandererName(req.data?.adjective, req.data?.noun);
  if (!name) throw new HttpsError("invalid-argument", "Pick both words from the lists.");
  await db.doc(`users/${uid}`).set({ name, nameSetAt: Date.now() }, { merge: true });
  return { name };
});

/**
 * Elder merge (the app has already merged on the phone): the keeper becomes an Elder and the other three
 * leave every collection for good (kept as records with mergedInto, so their history isn't lost).
 */
export const mergeElder = onCall(async (req) => {
  const uid = uidOf(req);
  const keeperId = String(req.data?.keeper ?? "").toUpperCase();
  const otherIds = (Array.isArray(req.data?.others) ? req.data.others : []).slice(0, 3).map((s: unknown) => String(s).toUpperCase());
  const now = Date.now();
  return db.runTransaction(async (tx) => {
    const keeperRef = db.doc(`kin/${keeperId}`);
    const keeper = (await tx.get(keeperRef)).data() as L.KinDoc | undefined;
    const others = [];
    for (const id of otherIds) others.push({ id, doc: (await tx.get(db.doc(`kin/${id}`))).data() as L.KinDoc | undefined });
    const user = (await tx.get(db.doc(`users/${uid}`))).data() ?? {};
    const problem = L.elderMergeProblem(keeperId, keeper, others, uid);
    if (problem) throw new HttpsError("failed-precondition", problem);
    const wanderer: string = user.name ?? "A Wanderer";
    tx.set(keeperRef, { isElder: true, history: [...(keeper!.history ?? []), { kind: "elder", date: now, wanderer }] }, { merge: true });
    for (const o of others) tx.set(db.doc(`kin/${o.id}`), { ownerUid: "", mergedInto: keeperId, mergedAt: now }, { merge: true });
    tx.set(db.doc(`users/${uid}`), { kinCount: FieldValue.increment(-3) }, { merge: true });
    return { ok: true };
  });
});

/** Every First Discoverer so far: { "fox_normal": { name, at }, ... }. The app asks at most once a day. */
export const worldFirsts = onCall(async (req) => {
  uidOf(req);
  const snap = await db.doc("meta/firsts").get();
  return { firsts: snap.data()?.firsts ?? {} };
});

/** This month's Great Migration: everyone's steps so far, and yours. The app asks at most every 15 minutes. */
export const migrationStatus = onCall(async (req) => {
  const uid = uidOf(req);
  const month = L.migrationMonth(Date.now());
  const shards = await db.collection(`migration/${month}/shards`).get();
  const total = shards.docs.reduce((sum, d) => sum + (d.get("steps") ?? 0), 0);
  const mine = (await db.doc(`users/${uid}`).get()).get(`migration.${month}`) ?? 0;
  return { month, totalSteps: total, mySteps: mine };
});

/**
 * Delete your account (App Store rule 5.1.1(v)): friends both ways, your friend code, open trades (cancelled),
 * the Wanderkin you own, your user record and your sign-in. World firsts you claimed stay, renamed "A Wanderer".
 * The shared Great Migration total keeps your anonymous steps. The game saved on the phone is untouched.
 */
export const deleteAccount = onCall(async (req) => {
  const uid = uidOf(req);
  const userRef = db.doc(`users/${uid}`);
  const me = (await userRef.get()).data() ?? {};
  const writer = db.bulkWriter();
  const friends = await db.collection(`users/${uid}/friends`).get();
  for (const f of friends.docs) {
    writer.delete(f.ref);
    writer.delete(db.doc(`users/${f.id}/friends/${uid}`));
  }
  if (me.friendCode) writer.delete(db.doc(`friendCodes/${me.friendCode}`));
  const trades = await db.collection("trades").where("players", "array-contains", uid).get();
  for (const t of trades.docs) if (t.get("status") === "open") writer.update(t.ref, { status: "cancelled" });
  const kin = await db.collection("kin").where("ownerUid", "==", uid).get();
  for (const k of kin.docs) writer.delete(k.ref);
  const firsts = await db.collection("firsts").where("uid", "==", uid).get();
  const renamed: Record<string, { name: string }> = {};
  for (const f of firsts.docs) {
    writer.update(f.ref, { name: L.ANONYMOUS_WANDERER, uid: "" });
    renamed[f.id] = { name: L.ANONYMOUS_WANDERER };
  }
  if (Object.keys(renamed).length) writer.set(db.doc("meta/firsts"), { firsts: renamed }, { merge: true });
  writer.delete(userRef);
  await writer.close();
  try { await getAuth().deleteUser(uid); } catch { /* already gone */ }
  return { ok: true, kinDeleted: kin.size, friendsRemoved: friends.size };
});
