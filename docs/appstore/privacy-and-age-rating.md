# Privacy nutrition label + age rating (DRAFT answers for App Store Connect)

Drafted Dec 9 2026 from what the code actually does. Re-check whenever a feature or SDK is added.
Sources: Firebase "App Store data collection" page (firebase.google.com/docs/ios/app-store-data-collection),
Apple "Age ratings" reference (developer.apple.com/help/app-store-connect/reference/age-ratings).

## What the app sends, and where
| Data | When | Where it goes | Why |
|---|---|---|---|
| Step totals since the last sync (counts only, no location, no health records) | Only when signed in | Our Cloud Functions (`syncSteps`) | Server-owned currency, anti-cheat, Great Migration total |
| Your Wanderkin (species, morph, coat, names you gave them, hatch date) | Only when signed in | Cloud Functions (`registerKin`) | Ownership, trading, world firsts |
| Apple user id (via Firebase Auth); the email Apple provides (often a private relay address) | Sign in with Apple (optional) | Firebase Authentication | Account |
| Wanderer name (two preset words), friend code, friend list, trades, preset trade messages | Only when signed in | Cloud Functions | Friends and trading |
| Country, language, time zone, OS version, app id (Firebase SDK, automatic) | Remote Config fetch, even when not signed in | Firebase Remote Config | Live events and feature switches |
| Caller IP (Firebase, automatic, not stored by us) | Any server call | Cloud Functions | Infrastructure |

Not collected: location, contacts, photos, health records (we read the step count from Motion & Fitness, not HealthKit), advertising id, analytics, crash reports, purchases. No ads SDK, no tracking.

## Proposed label answers
**Data used to track you:** None.

**Data linked to you** (only if you sign in):
- Contact Info > Email Address: App Functionality (only if Apple shares it; it's a relay address by default).
- Identifiers > User ID: App Functionality.
- Health & Fitness > Fitness (step counts): App Functionality.
- User Content > Other User Content (animal names, preset trade messages): App Functionality.
- Other Data (friend list, trade history): App Functionality.

**Data not linked to you:**
- Diagnostics? NO: we don't ship Crashlytics or analytics. Firebase's own SDK metadata (OS version etc.) is used only to serve config; Firebase's guidance says the user agent isn't linked to a user. Amin to decide whether to declare "Other Diagnostic Data: App Functionality, not linked" to be extra safe (recommended: yes, it costs nothing).

## Age rating answers (new questionnaire, 2025+)
| Question | Answer | Why |
|---|---|---|
| Parental controls / age assurance | No | Not built (yet) |
| Unrestricted web access | No | |
| User-generated content | No | No free text anywhere; names are preset words |
| Social media | No (see note) | Friends list + trades with friends only, no feed, no public profiles |
| Messaging and chat | No (decided Dec 9, approved overnight: presets only) | Only preset messages inside a trade window, between friends |
| Shared location | No | |
| Advertising | No | |
| Mature themes, sexuality, violence | None | Cozy creatures; dragon/thunderbird are not violent |
| Horror/fear | None | Mothman is cute in our style |
| Medical / health or wellness topics | Infrequent/mild "Health or Wellness Topics" OR None | Step counting is fitness; Amin's call. Recommend None (it's a game that counts steps, no health advice) |
| Gambling / simulated gambling | No | |
| Contests | No | Great Migration is a shared goal, no winners |
| Loot boxes | No | Eggs are random but can't be bought; steps can only be walked |

Expected rating: 4+.

**Note for Amin:** Apple may treat friend trading + preset messages as "Messaging and Chat". If reviewers push back,
the honest answer is still "preset messages only, friends only, no free text", which is the safest form it can take.
Kids' safety story for the review notes: no free text, friends added only by code, both-confirm trade window,
no real-money sales, every animal's history travels with it.

## Before submission (not done, needs Amin)
- Privacy policy and support pages are live on Firebase Hosting (see listing.md). Still needs a support email.
- App Review notes: a demo account isn't needed (sign-in is optional); explain Motion & Fitness use.
- Account deletion: BUILT (deleteAccount callable + Delete account on the account card). For Apple token revocation,
  Firebase's Apple provider needs its OAuth code-flow settings (Services ID, Team ID, Key ID, private key): Amin.
