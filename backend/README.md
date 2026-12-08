# Wanderkin backend (Firebase)

Cloud Functions and Firestore rules. The server owns every Wanderkin: the app reads its own data,
and every change (steps, trades, friends) goes through a function that checks the rules first.

- `functions/src/logic.ts` holds the pure rules (step sanity check, party bonus, trade locking, friend codes).
  They mirror the app's Swift rules. Test with `cd functions && npm install && npm test`.
- `functions/src/index.ts` holds the callable functions: `syncSteps`, `myFriendCode`, `addFriend`,
  `tradeOpen`, `tradeSetOffer`, `tradeSay`, `tradeConfirm`, `tradeCancel`.
- `firestore.rules` blocks direct writes from the app.

Deploying needs the Firebase project (Amin creates it) and `firebase deploy`. Cloud Functions need the Blaze (pay-as-you-go) plan.

## Deploying from GitHub (no computer, no stored keys)

Actions -> Backend -> Run workflow, tick "deploy". GitHub signs in to Google through Workload Identity
Federation (pool `github`, provider `github`, limited to CyberAmeen/wanderkin) as
`github-deploy@wanderkin-7496c.iam.gserviceaccount.com`. Project wanderkin-7496c is on Blaze with a $5 spend
cap on Cloud Run Functions (pauses functions for the month if reached).
