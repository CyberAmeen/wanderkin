// Pure game rules the server enforces. No Firebase imports here, so they're unit tested with node:test.
// These mirror the app's Swift rules (Wanderkin/Core/Game); the server's copy is the one that counts.

export const MAX_STEPS_PER_SYNC = 100_000;
/// A fast walker manages ~10,000 steps an hour; anything far beyond that is clamped.
export const MAX_STEPS_PER_HOUR = 15_000;
export const MAX_PER_SIDE = 4;
export const PRESETS = ["hello", "love", "thinking", "deal", "noThanks", "wow", "thanks"] as const;
export type Preset = (typeof PRESETS)[number];

/** Step sanity check: how many of the claimed steps to accept for the time window. */
export function acceptSteps(claimed: number, fromMs: number, toMs: number): number {
  if (!Number.isFinite(claimed) || claimed <= 0 || toMs <= fromMs) return 0;
  const hours = (toMs - fromMs) / 3_600_000;
  const cap = Math.min(MAX_STEPS_PER_SYNC, Math.ceil(hours * MAX_STEPS_PER_HOUR));
  return Math.min(Math.floor(claimed), cap);
}

/** Walking party bonus (Amin, Dec 8 2026): +20% per extra member up to 6, on the first 15,000 steps a day. */
export function partyBonus(steps: number, partySize: number, usedToday: number): { bonus: number; used: number } {
  const size = Math.min(Math.max(partySize, 1), 6);
  const m = 1 + 0.2 * (size - 1);
  if (m <= 1 || steps <= 0) return { bonus: 0, used: usedToday };
  const eligible = Math.min(steps, Math.max(0, 15_000 - usedToday));
  return { bonus: Math.round(eligible * (m - 1)), used: usedToday + eligible };
}

export interface TradeState {
  players: [string, string];
  offers: Record<string, string[]>;
  revision: number;
  confirmed: Record<string, number | null>;
  status: "open" | "done" | "cancelled";
}

export function newTrade(a: string, b: string): TradeState {
  return { players: [a, b], offers: { [a]: [], [b]: [] }, revision: 0, confirmed: { [a]: null, [b]: null }, status: "open" };
}

/** Any change to either offer resets both confirmations (the trade "locks"). */
export function setOffer(t: TradeState, uid: string, kinIds: string[]): TradeState {
  if (t.status !== "open" || !t.players.includes(uid)) throw new Error("not-allowed");
  const ids = [...new Set(kinIds)].slice(0, MAX_PER_SIDE);
  const same = ids.length === t.offers[uid].length && ids.every((id, i) => t.offers[uid][i] === id);
  if (same) return t;
  const [a, b] = t.players;
  return { ...t, offers: { ...t.offers, [uid]: ids }, revision: t.revision + 1, confirmed: { [a]: null, [b]: null } };
}

/** Confirm exactly the revision you saw; a stale confirmation is refused. */
export function confirm(t: TradeState, uid: string, revision: number): TradeState {
  if (t.status !== "open" || !t.players.includes(uid)) throw new Error("not-allowed");
  if (revision !== t.revision) throw new Error("stale");
  const [a, b] = t.players;
  if (t.offers[a].length === 0 && t.offers[b].length === 0) throw new Error("empty");
  return { ...t, confirmed: { ...t.confirmed, [uid]: revision } };
}

export function isComplete(t: TradeState): boolean {
  return t.status === "open" && t.players.every((p) => t.confirmed[p] === t.revision);
}

export interface KinDoc {
  ownerUid: string;
  isFirstKin?: boolean;
  isBuddy?: boolean;
  busy?: boolean; // on a trip or looking after a pairing egg
  history?: { kind: "hatched" | "traded"; date: number; wanderer: string }[];
  tradeCount?: number;
}

/** Why an animal can't be traded right now, or null if it can. */
export function untradeableReason(k: KinDoc, owner: string): string | null {
  if (k.ownerUid !== owner) return "not-owned";
  if (k.isBuddy) return "buddy";
  if (k.isFirstKin) return "first-kin";
  if (k.busy) return "busy";
  return null;
}

/** The animal after it changes hands: new owner, history grows, First Kin stays with its first owner. */
export function transfer(k: KinDoc, toUid: string, toName: string, now: number): KinDoc {
  return {
    ...k,
    ownerUid: toUid,
    isFirstKin: false,
    isBuddy: false,
    history: [...(k.history ?? []), { kind: "traded", date: now, wanderer: toName }],
    tradeCount: (k.tradeCount ?? 0) + 1,
  };
}

const ALPHABET = "23456789ABCDEFGHJKMNPQRSTUVWXYZ";

/** Same friend-code format and check character as the app (FriendCode.swift). */
export function normalizeFriendCode(input: string): string | null {
  const map: Record<string, string> = { "0": "Q", O: "Q", "1": "J", I: "J", L: "J" };
  const chars = [...input.toUpperCase()].filter((c) => c !== " " && c !== "-").map((c) => map[c] ?? c);
  if (chars.length !== 8 || !chars.every((c) => ALPHABET.includes(c))) return null;
  const sum = chars.slice(0, 7).reduce((s, c, i) => s + (i + 1) * ALPHABET.indexOf(c), 0);
  if (ALPHABET[sum % ALPHABET.length] !== chars[7]) return null;
  return chars.slice(0, 4).join("") + "-" + chars.slice(4).join("");
}

export function generateFriendCode(random: () => number = Math.random): string {
  const body = Array.from({ length: 7 }, () => ALPHABET[Math.floor(random() * ALPHABET.length)]);
  const sum = body.reduce((s, c, i) => s + (i + 1) * ALPHABET.indexOf(c), 0);
  const all = [...body, ALPHABET[sum % ALPHABET.length]];
  return all.slice(0, 4).join("") + "-" + all.slice(4).join("");
}
