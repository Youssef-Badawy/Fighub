# T-Shirt Art — Release Readiness

Last reviewed: 2026-12-19
Branch: `feat/t-shirt-art-standalone`
Latest reviewed commit: `be429f5a058002d3313bd538b91cf9b99dc814fb`
PR: [#14 — T-Shirt Art: company-shared printing app with unified accounts](https://github.com/Youssef-Badawy/Fighub/pull/14)

## Latest verified GitHub Actions

All three workflows passed for the latest reviewed commit:

- [T-Shirt Art Flutter checks — run 50499964322](https://github.com/Youssef-Badawy/Fighub/actions/runs/50499964322): passed. Worker syntax, collection-isolation checker, Firestore Emulator rules loading, Flutter analyze, Flutter tests, Android Debug APK build and artifact upload all succeeded.
- [FigHub Flutter checks — run 50499964346](https://github.com/Youssef-Badawy/Fighub/actions/runs/50499964346): passed.
- [FigHub debug APK — run 50499964987](https://github.com/Youssef-Badawy/Fighub/actions/runs/50499964987): passed.

T-Shirt Art artifact: `t-shirt-art-debug-apk`, 95,991,874 bytes (about 96 MB), expires 2026-12-26.
FigHub artifact: `fighub-debug-apk-0b118a519e709d202c0b4388e23e832538306d1a`, about 96 MB, expires 2026-12-26.

These are Debug test builds, not signed release builds. Passing CI does not prove live Firebase, Cloudinary, OneSignal, or device-to-device behavior.

## Production blockers

### OneSignal is not configured for T-Shirt Art

The Flutter app still contains the placeholder in `lib/one_signal_service.dart`:

`REPLACE_WITH_T_SHIRT_ART_ONESIGNAL_APP_ID`

Register an OneSignal Android app for package ID `com.tshirtart.app`, then put its public App ID in that file. Configure the matching Worker secrets without committing the REST key:

```sh
npx wrangler secret put ONESIGNAL_TSHIRT_ART_APP_ID --config fighub/wrangler.jsonc
npx wrangler secret put ONESIGNAL_TSHIRT_ART_REST_API_KEY --config fighub/wrangler.jsonc
```

The Worker selects a distinct OneSignal App ID and REST API key for T-Shirt Art; FigHub continues to use its existing credentials. Push delivery still needs a two-device live test.

### Cloudflare Worker deployment

The shared Worker code has passed syntax checks, but the latest T-Shirt Art changes have not been confirmed deployed to production. The repository contains a manual GitHub Actions workflow named **FigHub Worker deploy then Android debug APK**. It requires repository secrets `CLOUDFLARE_API_TOKEN` and `CLOUDFLARE_ACCOUNT_ID`; the workflow deploys the shared Worker and then builds FigHub's Debug APK.

Before running it, verify Cloudflare Worker secrets exist:
- `ONESIGNAL_REST_API_KEY` (existing FigHub)
- `CLOUDINARY_API_KEY`
- `CLOUDINARY_API_SECRET`
- `ONESIGNAL_TSHIRT_ART_APP_ID`
- `ONESIGNAL_TSHIRT_ART_REST_API_KEY`

Do not expose secret values in logs, Flutter, Firestore, or Git.

### Firestore production rules

The combined rules and indexes are mirrored between `fighub/` and `t_shirt_art/`; CI confirms the copies match and the emulator loads the rules. Production rules have not been deployed as part of this PR. The print-stock checkout rule now binds a decrement to creation of the matching buyer/product/seller order in the same atomic transaction. CI's static checker verifies these guards, but a dedicated Firestore Rules Unit Testing suite for transaction allow/deny cases is still recommended before production deployment.

### Cloudinary cleanup limitation

T-Shirt Art upload signing is routed through the shared Worker with app-specific upload folders and admin authorization for catalog uploads. Automatic rollback cleanup for partially uploaded files is intentionally paused because the Worker does not yet prove that an asset URL is unreferenced by every T-Shirt Art record. Orphaned uploads may therefore remain until a safe reference-aware cleanup path is implemented.

## Architecture and security boundary

Both apps share Firebase project `fighub-egypt-2026`, Firebase Authentication, and Firestore `(default)`. T-Shirt Art top-level collections use the `tshirt_art_` prefix. This is logical namespacing, not a hard client security boundary: records already exposed by FigHub rules to authenticated users may also be reachable by the same UID through another client. A hard boundary requires a separate Firebase project/default database or a separately billed named database.

## Device validation before release

- Sign-in/sign-out and same-account behavior in both apps.
- Products, offers, reservations, chat, message delivery/read state.
- Push notifications on two physical devices for each app.
- Image/video/audio upload and deletion, including app-folder ownership.
- Customer design requests and admin-only catalog management.
- Seller/admin permissions using separate test accounts.
- Print-product checkout: stock decrement and matching order creation succeed together; duplicate, mismatched, or unauthorized decrements are denied.
- Signed Android Release APK/AAB, install/upgrade test, and final regression.

## Current status

- CI and Debug APKs: passed for commit `be429f5a058002d3313bd538b91cf9b99dc814fb`.
- OneSignal T-Shirt Art: placeholder remains; live push not verified.
- Cloudinary: Worker code checks passed; production credentials/configuration and live upload/delete not re-verified in this pass.
- Production Firestore rules: not deployed by this PR.
- Production Worker: latest shared Worker changes not confirmed deployed.
- PR #14: open, Draft, unmerged.
- Play Store Release: not built or published.
