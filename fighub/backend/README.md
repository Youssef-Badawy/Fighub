# FigHub Push and Media Cleanup Backend

This Cloudflare Worker sends authenticated OneSignal push notifications and
performs authenticated Cloudinary cleanup for seller-owned products and offers.

Never store OneSignal REST API keys, Cloudinary API secrets, or other secrets
in Flutter code, Firestore documents, Git, or this repository.

## Required Cloudflare secrets

Set these once in the FigHub Worker environment:

```bash
npx wrangler secret put ONESIGNAL_REST_API_KEY
npx wrangler secret put CLOUDINARY_API_KEY
npx wrangler secret put CLOUDINARY_API_SECRET
```

Then deploy the tracked Worker entry point from the `fighub` directory (do not deploy a separate or stale `worker.js` file):

```bash
npx wrangler deploy backend/worker.js --name fighub --compatibility-date 2026-11-12
```

The Flutter app requests signed Cloudinary uploads from this same Worker using
the `signCloudinaryUpload` action. Both `image` and `video` resource types
are supported; Cloudinary audio uploads use the `video` resource type.
The Worker requires both `CLOUDINARY_API_KEY` and `CLOUDINARY_API_SECRET`
to be configured as Worker secrets before signed uploads can succeed.

After deployment, open `https://fighub.youssef-khaled-badawy.workers.dev/health`.
The read-only response reports whether the Cloudinary signing secrets are present;
it never returns the API key or API secret. `cloudinarySigningConfigured` must
be `true` before testing uploads.

The Cloudinary deletion endpoint requires a valid Firebase ID token and checks
the authenticated seller against the Firestore product or offer before deleting
only image/video assets listed on that record. Chat message attachments are not
sent to this endpoint and are never deleted by product or offer cleanup.

The Flutter app first marks a product or offer as soft-deleted in Firestore
(`isDeleted: true`) and keeps the source document available for ownership
verification. The Worker independently verifies that soft-delete flag before
removing the corresponding Cloudinary assets. The Firestore document is only
hard-deleted after remote cleanup succeeds. If Cloudinary cleanup fails, the
listing stays hidden and the document is retained for a retry on a later app
launch or authentication transition. A hidden listing is not proof that its
remote media has already been deleted.

## Unattached-upload rollback safety

The `cleanupUnattachedCloudinaryAssets` action is intentionally disabled for
now. Verifying only that a Cloudinary public ID belongs to the caller's folder
does not prove that the URL is absent from a product, offer, profile, or chat
message. The Worker now rejects this action with HTTP 409
(`UNATTACHED_CLEANUP_DISABLED`) and does not call Cloudinary destroy.

This is a temporary fail-safe: an upload that succeeds remotely but fails
before its Firestore reference is committed may remain as an orphaned asset.
Do not re-enable this action until a server-authoritative media registry or
complete reference-validation mechanism can prove that each requested asset
is unattached. Product/offer deletion continues through the separate
source-document ownership and soft-delete checks above.

For product/offer cleanup, the Worker also parses each requested Cloudinary URL
and requires its public ID to be under the authenticated seller's own
`fighub/<uid>/` folder (or that same user's `fighub/catalog/<uid>/` folder).
A URL merely copied into an owned Firestore listing is not sufficient proof of
Cloudinary asset ownership. Legacy assets outside these account-scoped folders
will be rejected for automatic deletion and need a separate safe migration or
manual cleanup path.

Offer cleanup also refuses to destroy media belonging to sold/settled offer
items. Their image URLs are copied into chat settlement history, so those
assets must remain available even after the marketplace offer is removed.

The Flutter `deleteUnattachedAssets` rollback helper is also paused locally:
it records the number of orphaned URLs in debug output and returns without
making a request that is guaranteed to receive HTTP 409. This keeps cleanup
failure from masking the original upload/Firestore error. Orphaned uploads may
remain until a verified cleanup mechanism is implemented.
