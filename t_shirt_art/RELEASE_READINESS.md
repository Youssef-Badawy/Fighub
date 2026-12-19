# T-Shirt Art — Release Readiness

Last verified checkpoint: 2026-12-19
Branch: `feat/t-shirt-art-standalone`
Verified source commit: `3ffb405b13da51e9b2a058d3b141866a655c1e64`

## Verified in GitHub Actions

Workflow run: [T-Shirt Art Flutter checks](https://github.com/Youssef-Badawy/Fighub/actions/runs/50495530673)

- Worker JavaScript syntax check passed.
- Company collection-isolation checker passed.
- Combined Firestore rules loaded successfully in the Firestore Emulator.
- `flutter analyze --no-fatal-infos` passed.
- `flutter test` passed.
- Android Debug APK build passed.
- Artifact `t-shirt-art-debug-apk` uploaded successfully (about 91.6 MB; expires 2026-12-26).

## Required before production

### 1. OneSignal

The Flutter app currently has a deliberate placeholder in `lib/one_signal_service.dart`:

`REPLACE_WITH_T_SHIRT_ART_ONESIGNAL_APP_ID`

Create/register the Android app in OneSignal using package ID `com.tshirtart.app`, then replace the placeholder with its public App ID. Do not put the REST API key in Flutter or Git.

Configure these Cloudflare Worker secrets for the T-Shirt Art app:

```sh
npx wrangler secret put ONESIGNAL_TSHIRT_ART_APP_ID --config fighub/wrangler.jsonc
npx wrangler secret put ONESIGNAL_TSHIRT_ART_REST_API_KEY --config fighub/wrangler.jsonc
```

The App ID is not a REST secret, but the Worker uses its own configured value so both values must refer to the same OneSignal app. Verify delivery on two real devices after deployment.

### 2. Firebase and Worker

- Keep the combined production rules and indexes in sync between `fighub/` and `t_shirt_art/`.
- Re-run Emulator validation before deploying.
- Review the combined rules against existing FigHub behavior and T-Shirt Art test accounts.
- Deploy the combined Firestore rules/indexes and Worker only after explicit release approval.
- Verify Cloudinary credentials are configured as Worker secrets; never commit them.

### 3. Security boundary

T-Shirt Art top-level collections use the `tshirt_art_` prefix in the shared `(default)` Firestore database. This is logical namespacing, not a hard client security boundary, because both apps share Firebase Authentication and Firestore. Any data exposed by existing FigHub rules to authenticated users may also be accessible to the same UID through another client. A hard boundary requires a separate Firebase project/default database or a separately billed named database.

### 4. Release build and device validation

The current artifact is a Debug build for testing, not a Play Store release. Before publishing:
- Test sign-in/sign-out and same-account behavior in both apps.
- Test products, offers, reservations, chat, read/delivery state, and notifications.
- Test image/video upload and deletion, including app-folder ownership.
- Test customer design requests and admin-only catalog management.
- Build and validate a signed Android Release APK/AAB.

## Current status

- CI and Debug APK: passed for the source commit above.
- OneSignal: not configured in source yet; Worker secret presence/delivery not verified.
- Production Firestore deployment: not performed.
- Production Worker deployment: not performed.
- PR #14: remains Draft and unmerged.
- Play Store Release: not built or published.
