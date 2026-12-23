# Company Shared Push and Media Worker

The company uses one Cloudflare Worker and one Cloudinary cloud for FigHub and
T-Shirt Art. Firebase Authentication is shared. Both apps use Firestore's
\`(default)\` database, while T-Shirt Art top-level business collections are
isolated with the \`tshirt_art_\` prefix.

## Worker secrets

Existing FigHub secrets remain unchanged:

\`\`\`bash
npx wrangler secret put ONESIGNAL_REST_API_KEY
npx wrangler secret put CLOUDINARY_API_KEY
npx wrangler secret put CLOUDINARY_API_SECRET
\`\`\`

T-Shirt Art requires its own OneSignal credentials:

\`\`\`bash
npx wrangler secret put ONESIGNAL_TSHIRT_ART_APP_ID
npx wrangler secret put ONESIGNAL_TSHIRT_ART_REST_API_KEY
\`\`\`

Do not put OneSignal REST keys or Cloudinary API secrets in Flutter, Firestore,
Git, or the app package.

## App routing and isolation

- Requests without \`appId\` retain the existing FigHub behavior.
- T-Shirt Art sends \`appId: "t_shirt_art"\`.
- Both apps use Firestore database \`(default)\`.
- FigHub paths remain unchanged.
- T-Shirt Art top-level paths are mapped to \`tshirt_art_<collection>\`, including
  users, products, offers, and chats.
- Nested paths such as chat messages and offer items remain under their
  namespaced parent documents.
- Signed Cloudinary uploads are restricted to \`fighub/\` or \`t_shirt_art/\`.
- Deletion checks ownership in the correct app-scoped collection and rejects
  public IDs outside that app's allowed folder set.
- Push delivery verifies chat membership and message ownership in the
  namespaced chat before selecting that app's OneSignal credentials.

## Syntax check and deployment

Run the syntax check from \`fighub/backend\`:

\`\`\`bash
npm test
\`\`\`

After validating both apps and confirming the T-Shirt Art OneSignal secrets
exist, deploy from the \`fighub\` directory so Wrangler reads \`wrangler.jsonc\`
and the shared Worker entry point:

\`\`\`bash
npx wrangler deploy
\`\`\`

Do not deploy until the full CI and cross-app isolation tests pass. Test
FigHub's existing push/media flows as well as T-Shirt Art's namespaced flows.
