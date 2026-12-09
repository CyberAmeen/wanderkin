import NAMES from "./names.json";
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
  history?: { kind: "hatched" | "traded" | "elder"; date: number; wanderer: string }[];
  tradeCount?: number;
  species?: string;
  isElder?: boolean;
  /** Set on the three that joined an Elder: they leave every collection for good. */
  mergedInto?: string;
}

/**
 * Four Grown of one species become one Elder (the app checks "Grown"; the server can't see growth yet).
 * The keeper stays; the other three join it. Returns why not, or null if the merge is fine.
 */
export function elderMergeProblem(keeperId: string, keeper: KinDoc | undefined,
                                  others: { id: string; doc: KinDoc | undefined }[], uid: string): string | null {
  const ids = [keeperId, ...others.map((o) => o.id)];
  if (others.length !== 3 || new Set(ids).size !== 4) return "need-four";
  const all = [keeper, ...others.map((o) => o.doc)];
  if (all.some((k) => !k || k.ownerUid !== uid || k.mergedInto)) return "not-owned";
  if (new Set(all.map((k) => k!.species)).size !== 1) return "mixed-species";
  if (all.some((k) => k!.isElder)) return "already-elder";
  if (others.some((o) => o.doc!.isFirstKin)) return "first-kin-must-be-keeper";
  if (all.some((k) => k!.busy)) return "busy";
  return null;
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

// ---- Registering hatched Wanderkin (Dec 9 2026) ----
// First slice of "the server owns every Wanderkin": the app hatches on the phone, then registers each animal here.
// The animal's id is its document id, so one animal can never exist twice or belong to two Wanderers.
// Later the server will roll hatches itself; until then this caps how many a Wanderer can register.

export const KIN_FREE_ALLOWANCE = 40;
export const STEPS_PER_EXTRA_KIN = 1_000;
const UUID_RE = /^[0-9A-F]{8}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{12}$/;
const SPECIES_RE = /^[a-z][a-z_]{1,39}$/;
const MORPHS = ["shadow", "cloud", "starlit"];

/** The fields the app sends for one hatched animal. */
export interface KinUpload {
  id: string;
  species: string;
  name?: string | null;
  hatchedAt: number;
  isFirstKin?: boolean;
  fromEgg?: string;
  parentSpecies?: string[] | null;
  morph?: string | null;
  carried?: string | null;
  starSeed?: string | null;
  constellation?: string | null;
  coat?: string | null;
  isElder?: boolean;
}

/** How many animals a Wanderer may own in total, given the steps the server has counted for them. */
export function kinAllowance(serverTotalSteps: number): number {
  return KIN_FREE_ALLOWANCE + Math.floor(Math.max(0, serverTotalSteps) / STEPS_PER_EXTRA_KIN);
}

/** Checks one upload and returns a clean copy, or an error code. */
export function cleanKinUpload(u: KinUpload, now: number): { kin: KinUpload } | { error: string } {
  if (!u || typeof u !== "object") return { error: "bad-kin" };
  const id = String(u.id ?? "").toUpperCase();
  if (!UUID_RE.test(id)) return { error: "bad-id" };
  if (!SPECIES_RE.test(String(u.species ?? ""))) return { error: "bad-species" };
  const hatchedAt = Number(u.hatchedAt);
  if (!Number.isFinite(hatchedAt) || hatchedAt < Date.UTC(2026, 0, 1) || hatchedAt > now + 5 * 60_000) return { error: "bad-date" };
  const morph = u.morph && MORPHS.includes(u.morph) ? u.morph : null;
  const str = (s: unknown, max: number) => (typeof s === "string" && s.length > 0 ? s.slice(0, max) : null);
  return {
    kin: {
      id,
      species: u.species,
      name: str(u.name, 24),
      hatchedAt,
      isFirstKin: u.isFirstKin === true,
      fromEgg: str(u.fromEgg, 16) ?? "starter",
      parentSpecies: Array.isArray(u.parentSpecies) ? u.parentSpecies.filter((s) => SPECIES_RE.test(s)).slice(0, 2) : null,
      morph,
      carried: u.carried && ["shadow", "cloud"].includes(u.carried) ? u.carried : null,
      starSeed: morph === "starlit" ? str(u.starSeed, 24) : null,
      constellation: morph === "starlit" ? str(u.constellation, 32) : null,
      coat: str(u.coat, 24),
      isElder: u.isElder === true,
    },
  };
}

/**
 * What to do with one registered animal, given what the server already has.
 * new = create it; rename = it's already yours (only the name may change); refuse = someone else's, or over the cap.
 */
export function registerDecision(
  existing: KinDoc | undefined,
  uid: string,
  ownedCount: number,
  allowance: number,
): "new" | "rename" | "refuse-taken" | "refuse-cap" {
  if (existing) return existing.ownerUid === uid ? "rename" : "refuse-taken";
  if (ownedCount >= allowance) return "refuse-cap";
  return "new";
}

// ---- Friends online (Dec 9 2026) ----
export const MAX_FRIENDS = 100;

/** Until Wanderers can pick a name, they're shown as "Wanderer" plus the first half of their friend code. */
export function defaultWandererName(code: string): string {
  return `Wanderer ${code.slice(0, 4)}`;
}

// ---- Online trades (Dec 9 2026) ----
/** The parts of an animal the other Wanderer sees in a trade window (never the owner's id). */
export function publicKin(id: string, k: Record<string, unknown>): Record<string, unknown> {
  const keep = ["species", "name", "hatchedAt", "fromEgg", "parentSpecies", "morph", "carried", "starSeed",
    "constellation", "coat", "isElder", "history", "tradeCount"];
  const out: Record<string, unknown> = { id };
  for (const key of keep) if (k[key] !== undefined && k[key] !== null) out[key] = k[key];
  return out;
}

// ---- Wanderer names (Dec 9 2026): two preset words, no free text ----
export function cleanWandererName(adjective: unknown, noun: unknown): string | null {
  if (typeof adjective !== "string" || typeof noun !== "string") return null;
  if (!NAMES.adjectives.includes(adjective) || !NAMES.nouns.includes(noun)) return null;
  return `${adjective} ${noun}`;
}

// ---- Anti-cheat (Dec 9 2026, overnight; numbers are generous first guesses, tune with real data) ----
/** Most steps the server credits in one UTC day. Ultra-marathon days still count; a shaken phone all day doesn't. */
export const MAX_STEPS_PER_DAY = 60_000;
/** After the first hour (moving an existing collection online), at most this many new animals a day. */
export const MAX_NEW_KIN_PER_DAY = 25;
export const MIGRATION_WINDOW_MS = 60 * 60 * 1000;
export const MAX_OPEN_TRADES = 5;

/** Steps to credit today given what was already credited today. */
export function dailyStepCap(accepted: number, alreadyToday: number): number {
  return Math.max(0, Math.min(accepted, MAX_STEPS_PER_DAY - Math.max(0, alreadyToday)));
}

/** How many new animals may be registered right now. */
export function newKinBudget(now: number, firstRegisteredAt: number | undefined, registeredToday: number): number {
  if (firstRegisteredAt === undefined || now - firstRegisteredAt < MIGRATION_WINDOW_MS) return Number.MAX_SAFE_INTEGER;
  return Math.max(0, MAX_NEW_KIN_PER_DAY - registeredToday);
}

/** Mythics only come from pairing eggs; Starlit needs a star seed. */
export function implausibleKin(k: KinUpload, mythics: readonly string[]): string | null {
  if (mythics.includes(k.species) && k.fromEgg !== "pairing") return "mythic-not-from-pairing";
  if (k.morph === "starlit" && !k.starSeed) return "starlit-without-stars";
  return null;
}

export const MYTHICS = ["phoenix", "kitsune", "griffin", "dragon", "thunderbird", "mothman", "nessie", "ahuizotl"] as const;

export function utcDay(ms: number): string {
  return new Date(ms).toISOString().slice(0, 10);
}

// MARK: Community firsts and the Great Migration (design doc "Proposed specs" §3)

/** Which "version" of a species an animal is, for First Discoverer: normal, shadow, cloud or starlit. */
export function firstKey(k: { species: string; morph?: string | null }): string {
  const version = k.morph && MORPHS.includes(k.morph) ? k.morph : "normal";
  return `${k.species}_${version}`;
}

/** The Great Migration runs per UTC calendar month: "2026-12". */
export function migrationMonth(ms: number): string {
  const d = new Date(ms);
  return `${d.getUTCFullYear()}-${String(d.getUTCMonth() + 1).padStart(2, "0")}`;
}

export const MIGRATION_SHARDS = 10;

/** Spread writes over shards so many phones syncing at once don't fight over one document. */
export function migrationShard(uid: string): number {
  let h = 0;
  for (const c of uid) h = (h * 31 + c.charCodeAt(0)) >>> 0;
  return h % MIGRATION_SHARDS;
}

/** Shown instead of a deleted player's name (world firsts, trade history). */
export const ANONYMOUS_WANDERER = "A Wanderer";
