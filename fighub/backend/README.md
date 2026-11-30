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

## Ordered production deployment and APK build

The manual GitHub Actions workflow
`.github/workflows/fighub-deploy-build.yml` is present on the default
branch. Select `fix/prebuild-stability-audit` as the workflow branch to
deploy the audited Worker source, verify `/health`, and then build the
Android debug APK. It does not run automatically on pushes or pull requests.

**This workflow does not deploy Firestore rules.** Production Firestore rules
remain on the current deployed version until the legacy reservation/chat
migration, compatibility review, and device-level acceptance tests are
complete. Do not add a Firebase token to this workflow or treat a successful
APK build as approval to publish Firestore rules.

Configure these repository Actions secrets before running it:

- `CLOUDFLARE_API_TOKEN`: Cloudflare API token with permission to deploy
  Workers scripts for the FigHub account.
- `CLOUDFLARE_ACCOUNT_ID`: Cloudflare account ID that owns the `fighub` Worker.

The Worker must already have its runtime secrets configured separately:
`ONESIGNAL_REST_API_KEY`, `CLOUDINARY_API_KEY`, and
`CLOUDINARY_API_SECRET`. The workflow stops before building if deployment
credentials are missing or if the health response does not confirm Cloudinary
signing and push configuration. The APK is uploaded as a seven-day workflow
artifact; no production app-store release is performed.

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


## Firestore reservation and settlement migration

The current application has two different reservation representations:

- Group-offer items already have an authoritative per-buyer record at
  `offers/{offerId}/items/{itemId}/reservations/{buyerId}`. Its status moves
  through `Waiting`, `Active`, `Cancelled`, and `Settled`.
- Ordinary products currently store the active buyer on the product document
  (`reservedBy`) and copy a mutable snapshot into the chat's `offerItems`
  array. Reservation and chat synchronization are separate operations in the
  buyer flow.

Do not create a second competing reservation ledger for group offers. Reuse
their existing reservation documents as the authoritative lifecycle record.

### Implementation status (2026-11-29)

The following parts are implemented on the `fix/prebuild-stability-audit` branch and covered by Firestore Emulator tests:

- Ordinary product reserve, buyer/seller cancel, rebook, individual sale, and settlement write the source product, per-buyer reservation ledger, normalized chat order, immutable lifecycle event, and temporary legacy chat projection atomically.
- Ordinary-product reconciliation checks the source product, reservation ledger, and normalized order. Contradictory or incomplete records are marked `NeedsReview` instead of being silently revived from a stale chat snapshot.
- 3D Printing purchase writes the stock decrement, print order, printing chat projection, ordinary reservation ledger, normalized order, and immutable reservation event in one transaction.
- Ordinary-product and 3D Printing settlement create immutable `chats/{chatId}/sales/{saleId}` records. Firestore rules reject sale-record updates and deletes.
- Individual offer-item sales and group-offer settlement also create immutable `chats/{chatId}/sales/{saleId}` records. Rules validate the sold offer item, settled buyer reservation, source offer seller, chat participants, item name, and price. Emulator tests reject forged offer sale prices and prohibit sale-record updates/deletes.
- Firestore Emulator tests cover ordinary reservation lifecycle, immutable events/sales, 3D Printing purchase plus settlement, and offer sale history.

Still pending:

- Offer items continue to use their existing per-buyer reservation documents. Their normalized chat-order projection is implemented across reserve, first-position claim, buyer/seller cancellation, individual sale, and group settlement. Append-only order events record reserve/rebook, claim, cancel, and settle transitions; waiting-list and waiting-list-cancellation events remain in the reservation's event subcollection because no active chat order exists yet. `reconcileChatItems` cross-checks the normalized order with the source item and reservation; missing or contradictory offer orders are quarantined as `NeedsReview`. The offer owner can cancel an active buyer reservation from the offer-management page; the source item, buyer reservation, normalized order, immutable events, and chat projection are updated atomically, and the buyer is notified after commit. Legacy backfill remains pending.
- Active offer reservation creation and first-in-waitlist claim update the source item, existing per-buyer reservation, immutable reservation event, directional legacy chat projection, and normalized `chats/{chatId}/orders/offer_{offerId}_{itemId}` record in one Firestore transaction. Rebooking is allowed only from a matching Cancelled order; Settled or inconsistent orders are rejected. Seller notification is dispatched after commit and is failure-safe. Buyer and seller cancellation update the source item, reservation, immutable cancellation event, legacy chat projection, and normalized order atomically; both fail closed if the active purchase chat or normalized order is missing or inconsistent. Seller cancellation is restricted by rules to the offer owner and records `actorRole: seller`; the buyer receives a failure-safe notification after commit. Individual offer sale and group settlement mark the normalized order Settled in the same transaction as the source item, reservation, and immutable sale record. Firestore rules validate offer orders against the source offer/item/reservation and require a matching immutable sale record before an order can be Settled. Waiting-list cancellation remains a source/reservation/event transaction because a waiting buyer has no active chat order.
- Legacy active reservations and completed sales still need a controlled, auditable backfill.
- During partial migration, `ChatPage` merges normalized orders/sales with legacy-only entries by stable source identity instead of switching wholesale to normalized data when the first new record appears. Normalized snapshots win on duplicates, and legacy `NeedsReview` quarantine markers remain in force. Shipping selection and purchase totals use the same merged active-item set.
- `ChatPage` now reads active chat items from normalized order documents and sold-item history from immutable sale documents first. It falls back to legacy `offerItems` / `settledOrders` for records that have not yet been backfilled, and preserves `NeedsReview` quarantine markers from the legacy projection. The current app no longer appends to `settledOrders`; it checks immutable sale records before allowing an offer item to be re-added. The `settledOrders` array remains a read-only compatibility fallback, while `offerItems` is still written as a compatibility projection. Firestore still permits legacy `settledOrders` writes until the updated APK is deployed and the compatibility cutover is safe.
- Production Firestore rules have not been deployed. Keep this branch and its rules tests separate from production until the remaining flows and migration are verified.

### Target model

1. Add `products/{productId}/reservations/{buyerId}` for ordinary product
   reservations. Keep source IDs, buyer ID, seller ID, status, created/cancelled/
   settled timestamps, and an immutable reservation identity. Product status
   remains a fast marketplace index, not the only audit record.
2. The normalized `chats/{chatId}/orders/{orderId}` read model is now
   implemented for ordinary products and group-offer items. Ordinary orders
   use `product_{productId}`; offer orders use
   `offer_{offerId}_{itemId}`. Source products/offers and their reservation
   records remain authoritative, and Firestore rules validate each order
   transition against the after-state of those records. Offer order state is
   written on reserve, first-position claim, cancel, individual sale, and group
   settlement. Offer order events are append-only under each normalized
   order for reserve/rebook, claim, cancel, and settle; waitlist events remain
   under the offer reservation until a buyer claims an active order. 3D Printing
   already creates a product-type normalized order, reservation ledger, and
   immutable reservation event in the same transaction as stock decrement and
   the printing-chat update. Its source order document retains
   `sourcePrintProductId` and `productType: print_order` to link back to the
   catalog item.
3. Immutable per-sale documents under `chats/{chatId}/sales/{saleId}`
   are now created for ordinary-product, group-offer, and 3D Printing
   settlements. Rules bind offer sale snapshots, including item name, price,
   and images, to the source offer item and settled buyer reservation. Keep
   the mutable `settledOrders` array only as a compatibility projection until
   all readers have moved to normalized orders and sale records.
4. Keep chat documents for conversation metadata, unread/read state, shipping
   workflow, and message preview only. New clients read order and sale
   subcollections; the old `offerItems` and `settledOrders` fields remain a
   read-only compatibility source while legacy chats are being migrated.
5. 3D Printing already commits stock decrement, source order creation,
   reservation ledger, normalized chat order, reservation event, and printing
   chat update atomically. Preserve its catalog-source validation and
   `sourcePrintProductId` link when extending the shared order readers.

### Required atomic transitions

- Buyer reserves an ordinary product: create the product reservation, change
  the product to `Reserved`, and create/update its chat order in one Firestore
  transaction.
- Buyer offer reservation and first-position waitlist claim create/update
  the existing reservation, source item, normalized chat order, legacy chat
  projection, and immutable reservation event atomically. A `Waiting`
  reservation does not create an active order until it claims first position.
- Buyer and seller cancellation update the source record, reservation,
  normalized order, legacy chat projection, and immutable cancellation event
  atomically. Seller-side offer cancellation is restricted to the offer owner,
  records the seller actor, and sends a failure-safe buyer notification after
  the transaction commits.
- Individual offer sale and two-party settlement validate source and active
  reservation state before atomically changing source/reservation/order state
  and creating immutable sale history. Seller-side offer cancellation and
  rebooking also update the source reservation, normalized order, legacy chat
  projection, and append-only events atomically. Confirmation flags are not
  proof of a valid sale by themselves. Ordinary product reserve/cancel/rebook/
  sale/settlement and 3D Printing purchase/settlement use normalized order and
  immutable lifecycle evidence.
- Retrying any client operation must be idempotent. A duplicate retry must not
  create a second order or sale.

### Safe rollout

1. Add emulator fixtures and tests for each valid transition and forged writes:
   participant replacement, cross-seller source IDs, altered item price/name,
   unauthorized cancellation, skipping waitlist priority, reactivating a sold
   item, duplicate sale IDs, fabricated sale snapshots, and direct mutation of
   legacy arrays.
2. Add new records and readers behind a per-chat model version. Continue to
   read legacy arrays for existing chats; do not make them authoritative for
   new chats.
3. Move every writer together: buyer reserve, seller reserve/cancel, buyer
   cancel, waitlist claim, offer rebook, individual sale, group settlement,
   3D Printing purchase, reconciliation, shipping selection, and chat totals.
4. Backfill legacy active reservations and completed sales with an idempotent,
   admin-controlled migration. Verify source records and participants before
   writing; quarantine ambiguous or inconsistent legacy entries instead of
   guessing.
5. After the minimum supported app version reads the new subcollections,
   deploy rules that reject all client writes to `offerItems` and
   `settledOrders`. Keep legacy reads until migration verification is complete.
6. Only then remove the old array readers and fields in a later release.

The ordinary-product and group-offer normalized order/event paths are now
implemented, and 3D Printing creates its normalized order, reservation ledger,
and reservation event atomically with stock decrement and the printing-chat
update. Immutable sale records are also implemented for ordinary products,
group offers, and 3D Printing. The remaining work is the controlled legacy
backfill/quarantine, expanded forged-chat/legacy-array regression coverage,
reader and writer cutover, and a staged rules rollout. Emulator coverage now
also rejects chat identity/participant replacement, non-participant chat updates,
forged message sender IDs, recipient edits/deletes, and invalid message receipt
transitions. Direct legacy-array mutation coverage remains pending because those
fields are still written by supported compatibility paths. The current changes
are on the draft audit branch only; no production schema or Firestore rules have
been deployed.

### Historical baseline before the first implementation pass (2026-11-29)

The first implementation pass must account for these concrete paths; changing only
`ProductService.reserveProduct` would leave the lifecycle inconsistent:

- `ProductService.reserveProduct` currently changes only the product document.
- `ChatService.addReservedProductToChat` separately creates or updates the
  ordinary chat's legacy `offerItems` entry. It currently permits replacing a
  previously `Cancelled` snapshot with a new `Reserved` snapshot.
- `ChatService.cancelReservedProductBySeller` already updates the product and
  legacy chat array in one transaction, then sends the buyer notification after
  commit. It currently has no per-buyer ordinary-product reservation record.
- `ProductService.cancelReservation` changes only the product document.
  Its caller must be moved to a transaction that also updates the reservation,
  normalized order, event, and legacy compatibility projection.
- `ChatService.removeReservedProductFromChat` is a legacy chat-only
  cancellation helper. It must not remain an independent authority once the
  source lifecycle is migrated; convert it to a projection/reconciliation helper
  or remove its write path after every caller is migrated.
- `ChatService.markOfferItemSold` and `finalizeSettlement` currently validate
  source product state and seller ownership, but ordinary products have no
  authoritative reservation document to validate. Both paths must read and
  transition the new reservation document and normalized order in the same
  transaction that marks the product sold and creates sale history.
- `ChatService.reconcileChatItems` reads source products and offer reservation
  documents to repair legacy snapshots. During rollout it must dual-read the
  new product reservation records and must never reactivate a cancelled or
  settled reservation merely because a stale chat snapshot says Reserved.

#### Required migration boundary

Do not introduce the product reservation subcollection as an optional side
write. The source product update, reservation create/update, normalized chat
order write, immutable lifecycle event, and legacy chat projection must be
committed together. Otherwise a crash or permission failure can leave a product
reserved without an order, or an order visible without a valid reservation.

For existing active product reservations that predate the new subcollection,
the first cancellation or sale transaction must use an explicit legacy
compatibility path: verify the product's `sellerId`, `reservedBy`, status,
chat buyer/seller IDs, and matching active legacy chat item before creating the
initial reservation record and transitioning it. Never synthesize an active
reservation for a missing or contradictory chat entry. Backfill remaining
legacy reservations separately with an admin-controlled, auditable migration.

The first code slice therefore needs coordinated updates to the buyer product
reservation entry point, seller cancellation, buyer cancellation, individual
sale, batch settlement, reconciliation, Firestore rules, and emulator fixtures.
The UI can continue reading the legacy array while the normalized order reader
is added; legacy arrays must not become writable by arbitrary participants once
all supported writers have migrated.

#### Additional transaction and validation gaps confirmed in implementation review

The full current implementations expose several concrete integrity gaps that must be
closed in the same migration slice:

1. `ProductService.reserveProduct` transaction only changes the product document.
   It does not create the chat, reservation ledger, normalized order, or lifecycle event.
2. `ChatService.addReservedProductToChat` trusts caller-supplied name, price, and
   image URLs. It does not read the source product or prove that the product is
   currently Reserved by the authenticated buyer before writing the chat snapshot.
3. `ProductService.cancelReservation` changes only the product status and reservation
   fields. It does not cancel the matching chat item or record who cancelled it.
4. `ChatService.cancelReservedProductBySeller` does atomically update product and
   legacy chat snapshot, but it has no per-buyer reservation document and currently
   does not reject the operation when the expected active chat item is missing.
5. `ChatService.markOfferItemSold` validates ordinary product status, buyer, seller,
   and copied item details, but does not validate an ordinary-product reservation
   record. It writes the legacy `settledOrders` array rather than a separate immutable
   sale record.
6. `ChatService.finalizeSettlement` validates every source product before writing,
   but ordinary product reservations still have no authoritative per-buyer record.
   Offer reservations do have one. This asymmetry must be removed without changing
   the existing offer reservation lifecycle.
7. `ChatService.reconcileChatItems` currently considers an ordinary product active
   based only on product status and `reservedBy`. Once the reservation ledger exists,
   it must require a matching active ledger record and treat missing/contradictory
   records as a quarantined legacy case rather than silently promoting a snapshot.
8. The chat rules still allow either participant to replace `offerItems`; the seller
   can append an arbitrary-shaped `settledOrders` list entry. Those permissions
   cannot be safely narrowed until every client writer has moved to validated
   reservation/order documents and legacy reads remain supported.

Implementation acceptance criteria for the coordinated change:

- All reads happen before writes inside each Firestore transaction.
- A reserve operation verifies source ownership/status and atomically writes source,
  per-buyer reservation, normalized order, lifecycle event, and temporary legacy
  projection.
- Buyer and seller cancellation both require an active reservation and atomically
  update source, reservation, order, event, and projection.
- Rebooking is a new lifecycle transition on the same stable reservation identity;
  it cannot overwrite or erase prior immutable events.
- Individual sale and batch settlement validate every active reservation and write
  immutable sale records in the same transaction as source/order transitions.
- Retries are idempotent; stale snapshots cannot resurrect Cancelled or Settled items.
- Firestore Emulator tests cover unauthorized users, wrong buyer/seller, missing chat
  item, duplicate reserve, cancellation, rebooking, individual sale, mixed/invalid
  settlement, and immutable event/sale records.
- Existing offer reservations and the 3D Printing atomic order flow remain compatible.

### Latest reconciliation hardening (2026-11-29)

- Reconciliation now rechecks both `Reserved` and legacy `Settled` chat projections against the authoritative source, per-buyer reservation ledger, and normalized order before retaining either state.
- A legacy `Settled` projection that does not match a fully settled source/reservation/order pair is quarantined as `NeedsReview`; it is never trusted merely because the chat array says Settled.
- Ordinary-product normalized order validation also checks the deterministic order ID and source-authoritative item name and price, in addition to buyer, seller, product, chat, and status.

- Settled-state reconciliation additionally requires the immutable per-sale document and validates its source identifiers, participants, item name, price, and Settled status. A missing or inconsistent sale document keeps the legacy chat projection quarantined; reconciliation never invents historical sales.
- This is a safety check, not an automatic historical backfill. It does not fabricate missing ledgers or sale records. Legacy records still require a separate admin-controlled report/backfill and review before legacy array writes can be disabled.
