# T-Shirt Art Session Checkpoint — 2026-12-20

## Project scope and working agreement
- Continue work on **T-Shirt Art only**.
- FigHub product development/build/release work is deferred until T-Shirt Art is complete.
- Do not merge PR #14 yet.
- Do not change shipping behavior or shipping configuration.
- Do not add third-party sellers: the official store account is the only seller; all other accounts are buyers.
- No buyer-to-buyer chat. A customer uses one conversation with the official store for purchases and design requests.

## Repository state
- Repository: https://github.com/Youssef-Badawy/Fighub
- Working branch: `feat/t-shirt-art-standalone`
- Pull request: #14 — https://github.com/Youssef-Badawy/Fighub/pull/14
- PR remains Draft/Open and **not merged**.
- Latest verified code commit before this checkpoint: `c71ce45463e98712dc2a2b08b5b19ded12906732`
- Local branch was updated from 12 commits behind to this commit using `git pull origin feat/t-shirt-art-standalone`.

## CI and Android APK
- Workflow: `.github/workflows/t-shirt-art-checks.yml`
- Successful run: https://github.com/Youssef-Badawy/Fighub/actions/runs/50655280306
- Run ID: `50655280306`
- Tested commit: `c71ce45463e98712dc2a2b08b5b19ded12906732`
- Successful steps include Worker syntax validation, company data-isolation check, Firestore rules emulator validation, `flutter pub get`, formatting, `flutter analyze --no-fatal-infos`, `flutter test`, Android debug APK build, and artifact upload.
- Artifact: `t-shirt-art-debug-apk`
- Artifact ID: `17378117023`
- Artifact size: 95,992,163 bytes; expires 2026-12-27.
- APK was downloaded from the artifact and made available in the conversation as `tshirt_art_release/app-debug.apk` (approximately 167.4 MB).
- This is a **Debug test APK**, not a production Release build.

## Firebase production rules
- Firebase project: `fighub-egypt-2026`
- User successfully ran `firebase deploy --only firestore:rules --project fighub-egypt-2026` from `/workspaces/Fighub/fighub` after switching to and pulling `feat/t-shirt-art-standalone`.
- Firebase confirmed: rules compiled successfully, uploaded successfully, and `Deploy complete!`
- Production Firestore rules are therefore deployed. Do not claim deployment is pending.

## Implemented behavior / architecture to preserve
- Standalone Flutter app lives under `t_shirt_art/`.
- Official catalog only; admin/owner manages products.
- Design request is visible to logged-in non-admin customers, not admin.
- Customer purchase and design request should open the same customer-to-official-store chat.
- Chat ID convention used for printing chat: `printing_<buyerUid>_<officialStoreUid>`.
- Chat list filters the printing chat type.
- Firestore rules were synchronized in `t_shirt_art/firestore.rules` and `fighub/firestore.rules`.
- Rules enforce admin-owned official catalog management and prevent creation of new buyer-to-buyer chats while preserving existing data.
- Account navigation waits for Firebase auth state and routes authenticated non-anonymous users to account page rather than showing sign-in again.
- FigHub's general Flutter checks and debug APK workflows are skipped for PRs from `feat/t-shirt-art-standalone`; they were verified skipped in prior runs.

## Next work session — resume here
1. User installs the Debug APK and performs mobile end-to-end testing.
2. Verify sign-in/account navigation (account icon should not send an authenticated user back to sign-in).
3. Verify admin can manage official catalog; ordinary buyers can browse, buy, and request designs but cannot manage catalog.
4. Verify purchase creates expected order/reservation and opens the official-store chat.
5. Verify design request from the same customer opens the exact same chat.
6. Verify buyer cannot create buyer-to-buyer chats or add another seller.
7. Record any errors with screenshots/logs and fix them on `feat/t-shirt-art-standalone`.
8. After end-to-end tests pass, prepare and validate a production Release build; do not merge PR until release readiness is reviewed.

## User's current testing status
- Debug APK link was provided to the user.
- Firebase production rules deployment succeeded.
- Mobile end-to-end testing has **not yet been confirmed**. Do not mark the app fully tested or release-ready until the user reports results and remaining tests are completed.
