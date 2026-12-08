// Wanderkin Cloud Functions (Firebase, Amin's pick Dec 8 2026).
// Every change to owned things goes through here; Firestore rules block direct client writes.
import { initializeApp } from "firebase-admin/app";
import { FieldValue, getFirestore } from "firebase-admin/firestore";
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
    const accepted = L.acceptSteps(steps, since, Math.min(to, Date.now()));
    const day = new Date(to).toISOString().slice(0, 10);
    const used = user.partyDay === day ? user.partyUsed ?? 0 : 0;
    const party = L.partyBonus(accepted, partySize ?? 1, used);
    tx.set(ref, {
      stepsThrough: Math.max(user.stepsThrough ?? 0, to),
      totalSteps: FieldValue.increment(accepted),
      wallet: FieldValue.increment(accepted + party.bonus),
      partyDay: day,
      partyUsed: party.used,
    }, { merge: true });
    return { accepted, bonus: party.bonus };
  });
});

/** Your friend code, made on first use and reserved so it's unique. */
export const myFriendCode = onCall(async (req) => {
  const uid = uidOf(req);
  const userRef = db.doc(`users/${uid}`);
  const existing = (await userRef.get()).data()?.friendCode;
  if (existing) return { code: existing };
  for (let i = 0; i < 5; i++) {
    const code = L.generateFriendCode();
    try {
      await db.runTransaction(async (tx) => {
        const codeRef = db.doc(`friendCodes/${code}`);
        if ((await tx.get(codeRef)).exists) throw new Error("taken");
        tx.set(codeRef, { uid });
        tx.set(userRef, { friendCode: code }, { merge: true });
      });
      return { code };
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
  const batch = db.batch();
  batch.set(db.doc(`users/${uid}/friends/${owner}`), { since: Date.now() });
  batch.set(db.doc(`users/${owner}/friends/${uid}`), { since: Date.now() });
  await batch.commit();
  return { ok: true };
});

/** Open a trade window with another Wanderer. */
export const tradeOpen = onCall(async (req) => {
  const uid = uidOf(req);
  const partner = String(req.data?.partnerUid ?? "");
  if (!partner || partner === uid) throw new HttpsError("invalid-argument", "Pick someone to trade with.");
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
