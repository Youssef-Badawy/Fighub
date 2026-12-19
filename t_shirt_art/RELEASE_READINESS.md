# T-Shirt Art — Release Readiness

Last reviewed: 2026-12-19
Branch: `feat/t-shirt-art-standalone`
PR: [#14 — T-Shirt Art: company-shared printing app with unified accounts](https://github.com/Youssef-Badawy/Fighub/pull/14)

## Latest verified GitHub Actions

The latest PR-head commit at review time is `4736266151bb142dc7f76422620aea25957e84b2`.

- [T-Shirt Art Flutter checks — run 156](https://github.com/Youssef-Badawy/Fighub/actions/runs/50496552911): passed. Worker syntax, collection-isolation check, Firestore Emulator rule loading, Flutter analyze, Flutter tests, Android Debug APK build and artifact upload all passed.
- [FigHub Flutter checks — run 1043](https://github.com/Youssef-Badawy/Fighub/actions/runs/50496552940): passed.
- [FigHub debug APK — run 465](https://github.com/Youssef-Badawy/Fighub/actions/runs/50496552943): passed.

T-Shirt Art artifact: `t-shirt-art-debug-apk`, about 91.6 MB, expires 2026-12-26.
FigHub artifact: `fighub-debug-apk-b17a241273c0b56b7a55ca8386f9f89d15826195`, about 91.7 MB, expires 2026-12-26.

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

The FigHub Worker deploy workflow currently checks the existing Worker health and FigHub integration configuration. It does not itself prove T-Shirt Art push delivery. Verify notifications on two real devices.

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

The combined rules and indexes are mirrored between `fighub/` and `t_shirt_art/`; CI confirms the copies match and the emulator loads the rules. Production rules have not been deployed as part of this PR. Deploy only after a final review against existing FigHub access patterns and testing both apps with separate customer/admin accounts.

## Architecture and security boundary

Both apps share Firebase project `fighub-egypt-2026`, Firebase Authentication, and Firestore `(default)`. T-Shirt Art top-level collections use the `tshirt_art_` prefix. This is logical namespacing, not a hard client security boundary: records already exposed by FigHub rules to authenticated users may also be reachable by the same UID through another client. A hard boundary requires a separate Firebase project/default database or a separately billed named database.

## Additional security fix — print stock checkout

The print marketplace checkout writes a new `tshirt_art_products/{orderId}` order document and decrements `tshirt_art_print_products/{productId}.stockQuantity` in the same Firestore transaction. The rules now require the stock update's `lastOrderId` to point to a newly created matching print order for the authenticated buyer and the same seller/product. This also permits the legitimate `lastOrderId` field update that the checkout already performs.

The static isolation checker now guards these rule conditions. Validation is running in [T-Shirt Art Flutter checks — run 159](https://github.com/Youssef-Badawy/Fighub/actions/runs/50498563447); do not treat it as passed until GitHub reports success.

## Device validation before release

- Sign-in/sign-out and same-account behavior in both apps.
- Products, offers, reservations, chat, message delivery/read state.
- Push notifications on two physical devices for each app.
- Image/video/audio upload and deletion, including app-folder ownership.
- Customer design requests and admin-only catalog management.
- Seller/admin permissions using separate test accounts.
- Signed Android Release APK/AAB, install/upgrade test, and final regression.

## Current status

- CI and Debug APKs: passed for latest PR-head validation.
- OneSignal T-Shirt Art: placeholder remains; live push not verified.
- Cloudinary: Worker code checks passed; production credentials/configuration and live upload/delete not re-verified in this pass.
- Production Firestore rules: not deployed by this PR.
- Production Worker: latest shared Worker changes not confirmed deployed.
- PR #14: open, Draft, unmerged.
- Play Store Release: not built or published.
