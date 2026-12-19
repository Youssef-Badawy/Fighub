import { jwtVerify, createRemoteJWKSet } from 'jose';

const FIREBASE_PROJECT_ID = 'fighub-egypt-2026';

const FIREBASE_ISSUER =
  `https://securetoken.google.com/${FIREBASE_PROJECT_ID}`;

const FIREBASE_KEYS = createRemoteJWKSet(
  new URL(
    'https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com',
  ),
);

const CLOUDINARY_CLOUD_NAME = 'jcfyuify';

function readStringField(fields, name) {
  return fields?.[name]?.stringValue ?? '';
}

function readStringArray(fields, name) {
  return fields?.[name]?.arrayValue?.values
      ?.map((value) => value.stringValue)
      .filter(Boolean) ?? [];
}

function cloudinaryPublicId(assetUrl) {
  let url;
  try {
    url = new URL(assetUrl);
  } catch (_) {
    throw new Error('Invalid Cloudinary asset URL');
  }

  if (url.hostname !== 'res.cloudinary.com') {
    throw new Error('Asset is not hosted by Cloudinary');
  }

  const parts = url.pathname.split('/').filter(Boolean);
  if (parts.length < 5 || parts[0] !== CLOUDINARY_CLOUD_NAME) {
    throw new Error('Cloudinary asset does not belong to this app');
  }

  const resourceType = parts[1];
  const uploadIndex = parts.indexOf('upload');
  if (!['image', 'video', 'raw'].includes(resourceType) ||
      uploadIndex < 0 || uploadIndex === parts.length - 1) {
    throw new Error('Unsupported Cloudinary asset URL');
  }

  let publicParts = parts.slice(uploadIndex + 1);

  // Cloudinary delivery URLs may contain transformation segments before the
  // version marker. Everything after the version is the actual public ID.
  const versionIndex = publicParts.findIndex((part) => /^v\d+$/.test(part));
  if (versionIndex >= 0) {
    publicParts = publicParts.slice(versionIndex + 1);
  } else {
    const isTransformation = (part) =>
      /^(?:a|b|c|d|e|f|fl|g|h|q|r|t|w|x|y|z|ar|ac|bo|br|co|cs|dl|dn|dpr|du|eo|if|ki|l|o|pg|p|so|sp|u|vc|vs|zoom)_[^/]+$/.test(part);
    while (publicParts.length > 1 && isTransformation(publicParts[0])) {
      publicParts.shift();
    }
  }

  if (publicParts.length === 0) throw new Error('Missing public ID');

  const last = publicParts.length - 1;
  publicParts[last] = publicParts[last].replace(/\.[^/.]+$/, '');
  return { resourceType, publicId: decodeURIComponent(publicParts.join('/')) };
}

async function deleteCloudinaryAsset(assetUrl, env, expectedFolders = ['fighub']) {
  const { resourceType, publicId } = cloudinaryPublicId(assetUrl);
  if (!expectedFolders.some((folder) => publicId.startsWith(`${folder}/`))) {
    throw new Error('Cloudinary asset is outside the requested app folder');
  }
  if (!env.CLOUDINARY_API_KEY || !env.CLOUDINARY_API_SECRET) {
    throw new Error('Cloudinary deletion credentials are not configured');
  }

  const timestamp = Math.floor(Date.now() / 1000).toString();
  const signatureText =
      `invalidate=true&public_id=${publicId}&timestamp=${timestamp}${env.CLOUDINARY_API_SECRET}`;
  const digest = await crypto.subtle.digest(
      'SHA-1',
      new TextEncoder().encode(signatureText),
  );
  const signature = Array.from(new Uint8Array(digest))
      .map((byte) => byte.toString(16).padStart(2, '0'))
      .join('');

  const form = new URLSearchParams({
    public_id: publicId,
    timestamp,
    api_key: env.CLOUDINARY_API_KEY,
    invalidate: 'true',
    signature,
  });

  const response = await fetch(
      `https://api.cloudinary.com/v1_1/${CLOUDINARY_CLOUD_NAME}/${resourceType}/destroy`,
      {
        method: 'POST',
        headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
        body: form,
      },
  );
  let result;
  try {
    result = await response.json();
  } catch (_) {
    throw new Error(
        'Cloudinary returned an unreadable response (' + response.status + ')',
    );
  }
  if (!response.ok || !['ok', 'not found'].includes(result.result)) {
    const detail = result.error?.message || result.result || 'Unknown Cloudinary error';
    throw new Error(
        'Cloudinary asset deletion failed (' + response.status + '): ' + detail,
    );
  }
}

function firestoreCollectionName(appId, collection) {
  return appId === 't_shirt_art' ? `tshirt_art_${collection}` : collection;
}

async function readFirestoreDocument(path, idToken, databaseId = '(default)') {
  const response = await fetch(
      `https://firestore.googleapis.com/v1/projects/${FIREBASE_PROJECT_ID}/databases/${(databaseId === '(default)' ? '(default)' : encodeURIComponent(databaseId))}/documents/${path}`,
      { headers: { Authorization: `Bearer ${idToken}` } },
  );
  if (response.status === 404) return null;
  if (!response.ok) {
    throw new Error('Firestore read failed (' + response.status + ')');
  }
  return response.json();
}


async function handleCloudinaryUploadSignature(body, payload, idToken, env) {
  const appId = body.appId ?? 'fighub';
  if (!['fighub', 't_shirt_art'].includes(appId)) {
    return new Response(JSON.stringify({ error: 'Unsupported app scope' }), {
      status: 400,
      headers: { 'Content-Type': 'application/json' },
    });
  }
  const purpose = body.purpose ?? 'standard';
  if (!['standard', 'catalog'].includes(purpose)) {
    return new Response(JSON.stringify({ error: 'Unsupported upload purpose' }), {
      status: 400,
      headers: { 'Content-Type': 'application/json' },
    });
  }
  if (purpose === 'catalog') {
    if (appId !== 't_shirt_art') {
      return new Response(JSON.stringify({ error: 'Catalog uploads are not available for this app scope' }), {
        status: 403,
        headers: { 'Content-Type': 'application/json' },
      });
    }
    const userDocument = await readFirestoreDocument(
      `${firestoreCollectionName(appId, 'users')}/${encodeURIComponent(payload.sub)}`,
      idToken,
      '(default)',
    );
    if (readStringField(userDocument?.fields, 'role') !== 'admin') {
      return new Response(JSON.stringify({ error: 'Administrator role required for catalog uploads' }), {
        status: 403,
        headers: { 'Content-Type': 'application/json' },
      });
    }
  }

  const resourceType = body.resourceType;
  if (!['image', 'video'].includes(resourceType)) {
    return new Response(JSON.stringify({ error: 'Unsupported upload resource type' }), {
      status: 400,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (payload.firebase?.sign_in_provider === 'anonymous') {
    return new Response(JSON.stringify({ error: 'A registered account is required to upload files' }), {
      status: 403,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (!env.CLOUDINARY_API_KEY || !env.CLOUDINARY_API_SECRET) {
    return new Response(JSON.stringify({ error: 'Cloudinary upload credentials are not configured on the company Worker' }), {
      status: 503,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  // Keep the upload folder server-controlled. The client receives only a
  // short-lived signature and never receives the Cloudinary API secret.
  const folder = appId === 't_shirt_art'
    ? (purpose === 'catalog' ? 't_shirt_art/catalog' : 't_shirt_art/uploads')
    : 'fighub';
  const timestamp = Math.floor(Date.now() / 1000).toString();
  const signatureText = `folder=${folder}&timestamp=${timestamp}${env.CLOUDINARY_API_SECRET}`;
  const digest = await crypto.subtle.digest(
    'SHA-1',
    new TextEncoder().encode(signatureText),
  );
  const signature = Array.from(new Uint8Array(digest))
    .map((byte) => byte.toString(16).padStart(2, '0'))
    .join('');

  return new Response(JSON.stringify({
    cloudName: CLOUDINARY_CLOUD_NAME,
    apiKey: env.CLOUDINARY_API_KEY,
    timestamp,
    signature,
    folder,
  }), {
    status: 200,
    headers: { 'Content-Type': 'application/json' },
  });
}

async function handleCloudinaryDeletion(body, payload, idToken, env) {
  const appId = body.appId ?? 'fighub';
  if (!['fighub', 't_shirt_art'].includes(appId)) {
    return new Response(JSON.stringify({ error: 'Unsupported app scope' }), {
      status: 400,
      headers: { 'Content-Type': 'application/json' },
    });
  }
  const databaseId = '(default)';
  const expectedFolders = appId === 't_shirt_art'
    ? ['t_shirt_art']
    : ['fighub', 'fighub_catalog', 'fighub_products'];
  const { ownerType, ownerId } = body;
  if (!ownerId || !['product', 'offer'].includes(ownerType)) {
    return new Response(JSON.stringify({ error: 'Invalid deletion request' }), {
      status: 400,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  const parentPath = ownerType === 'product'
      ? `${firestoreCollectionName(appId, 'products')}/${encodeURIComponent(ownerId)}`
      : `${firestoreCollectionName(appId, 'offers')}/${encodeURIComponent(ownerId)}`;
  const parent = await readFirestoreDocument(parentPath, idToken, databaseId);
  if (!parent || readStringField(parent.fields, 'sellerId') !== payload.sub) {
    return new Response(JSON.stringify({ error: 'Owner verification failed' }), {
      status: 403,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  const requestedUrls = new Set();
  if (ownerType === 'product') {
    const fields = parent.fields ?? {};
    const allowed = new Set([
      ...readStringArray(fields, 'imagePaths'),
      readStringField(fields, 'imagePath'),
    ].filter(Boolean));
    const urls = Array.isArray(body.assetUrls) ? body.assetUrls : [];
    for (const url of urls) {
      if (typeof url !== 'string' || !allowed.has(url)) {
        return new Response(JSON.stringify({ error: 'Asset ownership mismatch' }), {
          status: 403,
          headers: { 'Content-Type': 'application/json' },
        });
      }
      requestedUrls.add(url);
    }
    // Older product documents may not contain a status field. The Flutter
    // model treats those legacy products as Available, so keep the same rule.
    const productStatus = readStringField(fields, 'status') || 'Available';
    if (productStatus !== 'Available') {
      return new Response(JSON.stringify({ error: 'Only available products can be deleted' }), {
        status: 409,
        headers: { 'Content-Type': 'application/json' },
      });
    }
  } else {
    const items = Array.isArray(body.items) ? body.items : [];
    if (items.length > 100) {
      return new Response(JSON.stringify({ error: 'Too many offer items in one request' }), {
        status: 400,
        headers: { 'Content-Type': 'application/json' },
      });
    }
    for (const item of items) {
      if (!item || typeof item.itemId !== 'string' ||
          !Array.isArray(item.assetUrls)) {
        return new Response(JSON.stringify({ error: 'Invalid offer asset list' }), {
          status: 400,
          headers: { 'Content-Type': 'application/json' },
        });
      }
      const source = await readFirestoreDocument(
          `${firestoreCollectionName(appId, 'offers')}/${encodeURIComponent(ownerId)}/items/${encodeURIComponent(item.itemId)}`,
          idToken,
          databaseId,
      );
      if (!source) {
        if (item.assetUrls.length === 0) continue;
        return new Response(JSON.stringify({ error: 'Offer item not found' }), {
          status: 404,
          headers: { 'Content-Type': 'application/json' },
        });
      }
      const allowed = new Set([
        ...readStringArray(source.fields, 'imagePaths'),
        readStringField(source.fields, 'imagePath'),
      ].filter(Boolean));
      for (const url of item.assetUrls) {
        if (typeof url !== 'string' || !allowed.has(url)) {
          return new Response(JSON.stringify({ error: 'Asset ownership mismatch' }), {
            status: 403,
            headers: { 'Content-Type': 'application/json' },
          });
        }
        requestedUrls.add(url);
      }
    }
  }

  for (const assetUrl of requestedUrls) {
    await deleteCloudinaryAsset(assetUrl, env, expectedFolders);
  }

  return new Response(JSON.stringify({
    success: true,
    deletedAssets: requestedUrls.size,
  }), {
    status: 200,
    headers: { 'Content-Type': 'application/json' },
  });
}

export default {
  async fetch(request, env) {
    if (request.method !== 'POST') {
      return new Response('Method Not Allowed', {
        status: 405,
      });
    }

    try {
      const authHeader = request.headers.get('Authorization');

      if (!authHeader ||
          !authHeader.startsWith('Bearer ')) {
        return new Response(
          JSON.stringify({
            error: 'Unauthorized',
          }),
          {
            status: 401,
            headers: {
              'Content-Type': 'application/json',
            },
          },
        );
      }

      const idToken = authHeader.substring(7);

      const { payload } = await jwtVerify(
        idToken,
        FIREBASE_KEYS,
        {
          issuer: FIREBASE_ISSUER,
          audience: FIREBASE_PROJECT_ID,
        },
      );

      if (!payload.sub) {
        return new Response(
          JSON.stringify({
            error: 'Invalid Firebase user',
          }),
          {
            status: 401,
            headers: {
              'Content-Type': 'application/json',
            },
          },
        );
      }

      const body = await request.json();

      if (body.action === 'signCloudinaryUpload') {
        return await handleCloudinaryUploadSignature(body, payload, idToken, env);
      }

      if (body.action === 'deleteCloudinaryAssets') {
        try {
          return await handleCloudinaryDeletion(body, payload, idToken, env);
        } catch (error) {
          console.error('Cloudinary asset cleanup failed:', error);
          return new Response(
              JSON.stringify({ error: error.message || 'Cloudinary asset cleanup failed' }),
              {
                status: 502,
                headers: { 'Content-Type': 'application/json' },
              },
          );
        }
      }

      const appId = body.appId ?? 'fighub';
      if (!['fighub', 't_shirt_art'].includes(appId)) {
        return new Response(JSON.stringify({ error: 'Unsupported app scope' }), {
          status: 400,
          headers: { 'Content-Type': 'application/json' },
        });
      }
      const databaseId = appId === 't_shirt_art' ? 'tshirt-art' : '(default)';
      const {
        userId,
        chatId,
        messageId,
        title,
        message,
      } = body;

      if (!userId || !chatId || !messageId || !title || !message) {
        return new Response(
          JSON.stringify({
            error:
              'userId, chatId, messageId, title and message are required',
          }),
          {
            status: 400,
            headers: {
              'Content-Type': 'application/json',
            },
          },
        );
      }

      // A valid Firebase token alone must not let a user push
      // arbitrary recipients. Read the chat using the caller's token so
      // Firestore security rules verify membership before sending.
      const chatResponse = await fetch(
        `https://firestore.googleapis.com/v1/projects/${FIREBASE_PROJECT_ID}/databases/${(databaseId === '(default)' ? '(default)' : encodeURIComponent(databaseId))}/documents/${firestoreCollectionName(appId, 'chats')}/${encodeURIComponent(chatId)}`,
        {
          headers: {
            Authorization: `Bearer ${idToken}`,
          },
        },
      );

      if (!chatResponse.ok) {
        return new Response(
          JSON.stringify({ error: 'Chat access denied' }),
          {
            status: 403,
            headers: { 'Content-Type': 'application/json' },
          },
        );
      }

      const chatDocument = await chatResponse.json();
      const participants =
        chatDocument.fields?.participants?.arrayValue?.values
          ?.map((value) => value.stringValue)
          .filter(Boolean) ?? [];

      if (
        !participants.includes(payload.sub) ||
        !participants.includes(userId) ||
        userId === payload.sub
      ) {
        return new Response(
          JSON.stringify({ error: 'Recipient is not a chat participant' }),
          {
            status: 403,
            headers: { 'Content-Type': 'application/json' },
          },
        );
      }

      // Only deliver a push for a message that actually exists in this chat
      // and was created by the authenticated caller.
      const messageResponse = await fetch(
        `https://firestore.googleapis.com/v1/projects/${FIREBASE_PROJECT_ID}/databases/${(databaseId === '(default)' ? '(default)' : encodeURIComponent(databaseId))}/documents/${firestoreCollectionName(appId, 'chats')}/${encodeURIComponent(chatId)}/messages/${encodeURIComponent(messageId)}`,
        {
          headers: {
            Authorization: `Bearer ${idToken}`,
          },
        },
      );

      if (!messageResponse.ok) {
        return new Response(
          JSON.stringify({ error: 'Message access denied' }),
          {
            status: 403,
            headers: { 'Content-Type': 'application/json' },
          },
        );
      }

      const messageDocument = await messageResponse.json();
      const senderId = messageDocument.fields?.senderId?.stringValue;

      if (senderId !== payload.sub) {
        return new Response(
          JSON.stringify({ error: 'Message sender does not match caller' }),
          {
            status: 403,
            headers: { 'Content-Type': 'application/json' },
          },
        );
      }

      const oneSignalAppId = appId === 't_shirt_art'
        ? env.ONESIGNAL_TSHIRT_ART_APP_ID
        : 'e8996f31-dd11-4713-ae16-5e8e8635e737';
      const oneSignalRestApiKey = appId === 't_shirt_art'
        ? env.ONESIGNAL_TSHIRT_ART_REST_API_KEY
        : env.ONESIGNAL_REST_API_KEY;
      if (!oneSignalAppId || !oneSignalRestApiKey) {
        return new Response(
          JSON.stringify({ error: 'Push notifications are not configured for this app' }),
          { status: 503, headers: { 'Content-Type': 'application/json' } },
        );
      }

      const response = await fetch(
        'https://api.onesignal.com/notifications',
        {
          method: 'POST',
          headers: {
            'Content-Type': 'application/json',
            Authorization:
              `Key ${oneSignalRestApiKey}`,
          },
          body: JSON.stringify({
            app_id: oneSignalAppId,
            target_channel: 'push',
            include_aliases: {
              external_id: [userId],
            },
            headings: {
              en: title,
              ar: title,
            },
            contents: {
              en: message,
              ar: message,
            },
          }),
        },
      );

      const result = await response.text();

      return new Response(result, {
        status: response.status,
        headers: {
          'Content-Type': 'application/json',
        },
      });
    } catch (error) {
      // Keep detailed diagnostics in Cloudflare logs without exposing tokens,
      // request headers, or Cloudinary secrets to the mobile client.
      console.error('COMPANY WORKER REQUEST ERROR:', error);
      return new Response(
        JSON.stringify({
          error: 'Unauthorized',
        }),
        {
          status: 401,
          headers: {
            'Content-Type': 'application/json',
          },
        },
      );
    }
  },
};
