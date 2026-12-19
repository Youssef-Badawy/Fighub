# Company Shared Push and Media Worker

The company uses one Cloudflare Worker and one Cloudinary cloud for FigHub and
T-Shirt Art. Firebase Authentication is shared, while each app's business
records live in its own Firestore database.

## Worker secrets

Existing FigHub secrets remain unchanged:

```bash
npx wrangler secret put ONESIGNAL_REST_API_KEY
npx wrangler secret put CLOUDINARY_API_KEY
npx wrangler secret put CLOUDINARY_API_SECRET
```

After creating the T-Shirt Art app inside the same OneSignal organization,
add its app-specific credentials to the same Worker:

```bash
npx wrangler secret put ONESIGNAL_TSHIRT_ART_APP_ID
npx wrangler secret put ONESIGNAL_TSHIRT_ART_REST_API_KEY
```

OneSignal App IDs and REST API keys are app-specific, even when both apps
belong to the same OneSignal organization. Do not reuse the FigHub App ID or
REST API key for T-Shirt Art.

## App routing and isolation

- Requests without `appId` retain the existing FigHub behavior.
- T-Shirt Art sends `appId: "t_shirt_art"`.
- FigHub data is read from Firestore database `(default)`.
- T-Shirt Art data is read from Firestore database `tshirt-art`.
- Signed Cloudinary uploads are restricted to `fighub/` or `t_shirt_art/`
  according to the app scope.
- FigHub deletion retains compatibility with its legacy `fighub_catalog/` and
  `fighub_products/` folders. T-Shirt Art deletion is restricted only to
  `t_shirt_art/`.
- Cloudinary deletion checks the product/offer owner in the selected Firestore
  database and rejects public IDs outside that app's allowed folder set.
- Push delivery verifies chat membership and message ownership in the selected
  Firestore database before selecting that app's OneSignal credentials.

The Worker validates Firebase ID tokens. Never put OneSignal REST keys or
Cloudinary API secrets in Flutter code, Firestore documents, Git, or the app.

## Syntax check and deployment

Run the syntax check from `fighub/backend`:

```bash
npm test
```

After validating both apps and confirming the required T-Shirt Art OneSignal
secrets exist, deploy from the `fighub` directory so Wrangler reads
`wrangler.jsonc` and its shared Worker entry point:

```bash
npx wrangler deploy
```

Do not deploy a stale or separate Worker entry point. The current production
Worker is shared by both apps, so test FigHub's existing push and media flows
as well as T-Shirt Art's namespaced flows before deployment.
