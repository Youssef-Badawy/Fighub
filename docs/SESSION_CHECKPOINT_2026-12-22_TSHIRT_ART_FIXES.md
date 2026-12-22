# T-Shirt Art Fixes Checkpoint — 2026-12-22

## Scope and guardrails
- Work only on the standalone T-Shirt Art app under `t_shirt_art/`.
- FigHub development is still deferred. PR #14 must remain Draft/Open and unmerged.
- Do not change shipping logic or settings.
- The official T-Shirt Art account is the only seller. Other registered accounts are buyers.
- No buyer-to-buyer conversations. Buyer conversations must be with the official admin/store account.
- The new first-order gift is a manually fulfilled promotion: buyer orders one item, chooses another item as a gift, and the store confirms/fulfills it in the chat. Do not add coupon, stock, payment, or shipping automation for this promotion.

## Repository
- Repo: https://github.com/Youssef-Badawy/Fighub
- Branch: `feat/t-shirt-art-standalone`
- PR #14: https://github.com/Youssef-Badawy/Fighub/pull/14
- Latest code commit at checkpoint: `c6795390f4c54627fac518f7d059b8240a5ec27a`
- PR remains Draft/Open, not merged.

## Changes committed in this session
1. Admin catalog entry:
   - Tapping a category as an admin checks the user's T-Shirt Art role and opens the admin catalog directly at that category.
   - If a legacy official catalog document is missing `ownerId`, the admin setup path repairs it before opening.
   - The admin page uses `isAdminCatalog: true`, enabling the add-product controls.
   - Firestore product creation rules still require role=admin, official business ownership, `catalogManaged=true`, and `catalogOwnerId=auth.uid`.
2. Buyer catalog:
   - Customer catalog stays read-only.
   - Design request button is now visible to registered non-admin buyers on the customer catalog page (the previous condition incorrectly hid it).
3. Chat:
   - Purchase transaction creates/updates the shared printing chat and opens it automatically.
   - After a successful purchase, the app attempts to send a real chat message naming the ordered item and asking the store to confirm the order and the gift selection. Message/notification delivery is best-effort and does not undo a committed order.
   - Design request creates the request, sends its details (and optional reference image) into the same `printing_<buyerUid>_<officialStoreUid>` chat, and opens that chat.
   - Buyer-only support icon appears in the top bar for registered non-admin users and opens the same official-store printing chat.
4. Firestore security:
   - Updated both `t_shirt_art/firestore.rules` and `fighub/firestore.rules` identically.
   - New printing chat creation requires the caller to be the buyer, a non-admin buyer profile, a two-person participant list, `chatType='printing'`, and an admin seller profile.
   - The T-Shirt Art static company-isolation check now asserts these chat rules and admin-only catalog product creation.
   - These latest rule changes have NOT yet been deployed to production. The earlier deployment from 2026-12-20 predates these chat-rule changes.
5. Category icons:
   - `مجسمات` uses a 3D-object icon.
   - `خشبيات` uses a toy/wooden-figure-style icon rather than a sofa.
6. First-order gift promotion:
   - Buyers only; admin is excluded by role check.
   - Dialog says: order any item and choose another item as a gift with the first order; send the gift choice in the store chat for confirmation.
   - Display is once per customer per device using SharedPreferences.
   - It is checked after returning from sign-in/account navigation and on startup for an already-authenticated restored buyer session.
   - No automatic coupon, gift stock, or fulfillment logic was introduced.
7. Logo:
   - Restored the original embedded T-Shirt Art artwork as the source (did not replace the brand with a newly invented mark).
   - CI script converts it to a 1024x1024 PNG with high-quality resampling and sharpening for app, native splash, and launcher icon.
   - Workflow installs Pillow before generating the assets.
8. CI:
   - Removed the now-unused old official-catalog navigation helper after it caused `flutter analyze` to fail.
   - The only analyzer warning in the earlier failed run was that unused helper; all other output was informational.
   - Added static assertions for buyer-to-admin-only printing chats and admin-managed product creation.

## Current CI status
- Latest workflow run for latest code commit `c6795390f4c54627fac518f7d059b8240a5ec27a`:
  - Run ID: `51104251716`
  - URL: https://github.com/Youssef-Badawy/Fighub/actions/runs/51104251716
  - Last observed: in progress, Flutter setup step running; no final conclusion yet.
- Earlier runs were cancelled by newer commits due workflow concurrency. Do not treat cancelled runs as test failures.
- The first failed run `51102555882` was due one unused helper warning. That helper has since been removed.
- Do not issue a new APK link until the latest successful run uploads the artifact `t-shirt-art-debug-apk`.

## Firebase production status
- Project: `fighub-egypt-2026`.
- Rules were successfully deployed by the user on 2026-12-20, but that deployment was before the new buyer-to-admin-only chat-create rule.
- After latest CI passes, user must deploy the updated combined rules from this branch:
  ```bash
  cd /workspaces/Fighub/fighub
  git fetch origin
  git switch feat/t-shirt-art-standalone
  git pull origin feat/t-shirt-art-standalone
  firebase deploy --only firestore:rules --project fighub-egypt-2026
  ```
- Do not claim the latest rules are deployed until the user runs this command and confirms success.

## Deferred / not implemented
- Google/Facebook sign-in was not added. It needs Firebase OAuth provider setup and platform configuration; user explicitly said to skip it if it risks breaking the app. Revisit only after core app flows are stable.
- Performance has not been benchmarked on a physical phone. The app already uses image cache sizing in catalog tiles and background/non-blocking notification initialization; verify actual launch/scroll/network behavior on the user's phone before claiming measured speed.
- Shipping behavior remains untouched.

## Next actions
1. Poll run `51104251716` until it completes; inspect logs if it fails.
2. Confirm tests, analyze, Android debug build, and artifact upload all succeed on the latest code.
3. User deploys the updated Firestore rules from the branch using the command above.
4. User installs the new APK and tests:
   - admin can add a product from each category;
   - buyer cannot add products;
   - buyer sees the contact-store icon and it opens the official store chat;
   - purchase sends item details into the chat and opens it;
   - design request opens that same chat;
   - buyer sees the first-order gift dialog; admin does not;
   - original brand logo appears on launcher, splash, and sign-in screen.
5. Only after end-to-end tests pass, prepare the production Release build. Do not merge PR #14 before release readiness review.
