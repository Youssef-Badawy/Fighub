import { readFile } from 'node:fs/promises';
import {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} from '@firebase/rules-unit-testing';
import {
  collection,
  doc,
  getDoc,
  runTransaction,
  serverTimestamp,
  setDoc,
  updateDoc,
} from 'firebase/firestore';

const rules = await readFile(new URL('../firestore.rules', import.meta.url), 'utf8');
const testEnv = await initializeTestEnvironment({
  projectId: 'demo-tshirt-art',
  firestore: {
    host: '127.0.0.1',
    port: 8080,
    rules,
  },
});

const passed = [];
async function check(name, action) {
  await action();
  passed.push(name);
  console.log('PASS ' + name);
}

try {
  await testEnv.clearFirestore();
  await testEnv.withSecurityRulesDisabled(async ({ firestore }) => {
    const { setDoc: seed } = await import('firebase/firestore');
    await seed(doc(firestore, 'tshirt_art_users/admin-uid'), {
      role: 'admin', name: 'T-Shirt Art Admin',
    });
    await seed(doc(firestore, 'tshirt_art_users/buyer-uid'), {
      role: 'user', name: 'Buyer One',
    });
    await seed(doc(firestore, 'tshirt_art_users/buyer-two'), {
      role: 'user', name: 'Buyer Two',
    });
    await seed(doc(firestore, 'tshirt_art_print_businesses/admin-uid'), {
      ownerId: 'admin-uid',
      officialCatalog: true,
      active: true,
      name: 'T-Shirt Art Official Store',
    });
    await seed(doc(firestore, 'tshirt_art_print_products/catalog-stock-test'), {
      sellerId: 'admin-uid',
      catalogOwnerId: 'admin-uid',
      catalogManaged: true,
      name: 'Test T-Shirt',
      price: '450',
      stockQuantity: 3,
      category: 'تيشيرتات',
      description: 'Rules test item',
      imageUrl: 'https://example.com/test.jpg',
      active: true,
    });
    await seed(doc(firestore, 'tshirt_art_products/private-order-other'), {
      productType: 'print_order',
      buyerId: 'buyer-two',
      sellerId: 'admin-uid',
      status: 'Reserved',
    });
  });

  const adminDb = testEnv.authenticatedContext('admin-uid').firestore();
  const buyerDb = testEnv.authenticatedContext('buyer-uid').firestore();
  const otherBuyerDb = testEnv.authenticatedContext('buyer-two').firestore();
  const attackerDb = testEnv.authenticatedContext('attacker-uid').firestore();

  await check('buyer cannot create an admin profile', () =>
    assertFails(setDoc(doc(attackerDb, 'tshirt_art_users/attacker-uid'), {
      role: 'admin', name: 'Attacker',
    })),
  );
  await check('buyer cannot change their role to admin', () =>
    assertFails(updateDoc(doc(buyerDb, 'tshirt_art_users/buyer-uid'), {
      role: 'admin',
    })),
  );
  await check('buyer cannot grant themselves an admin seller badge', () =>
    assertFails(setDoc(doc(buyerDb, 'tshirt_art_seller_profiles/buyer-uid'), {
      name: 'Buyer One', isAdmin: true,
    })),
  );
  await check('buyer cannot create a fake official store', () =>
    assertFails(setDoc(doc(buyerDb, 'tshirt_art_print_businesses/buyer-uid'), {
      ownerId: 'buyer-uid', officialCatalog: true, active: true,
    })),
  );

  await check('admin can publish an official catalog product', () =>
    assertSucceeds(setDoc(doc(adminDb, 'tshirt_art_print_products/admin-product'), {
      sellerId: 'admin-uid',
      catalogOwnerId: 'admin-uid',
      catalogManaged: true,
      name: 'Admin Product',
      price: '450',
      stockQuantity: 2,
      category: 'تيشيرتات',
      description: '',
      imageUrl: 'https://example.com/admin.jpg',
      active: true,
      createdAt: serverTimestamp(),
      updatedAt: serverTimestamp(),
    })),
  );
  await check('buyer cannot publish a catalog product', () =>
    assertFails(setDoc(doc(buyerDb, 'tshirt_art_print_products/buyer-product'), {
      sellerId: 'buyer-uid',
      catalogOwnerId: 'buyer-uid',
      catalogManaged: true,
      name: 'Fake Product',
      price: '1',
      stockQuantity: 1,
      category: 'تيشيرتات',
      description: '',
      imageUrl: 'https://example.com/fake.jpg',
      active: true,
    })),
  );
  await check('buyer can read the public official catalog', () =>
    assertSucceeds(getDoc(doc(buyerDb, 'tshirt_art_print_products/catalog-stock-test'))),
  );
  await check('buyer cannot change catalog price or stock directly', () =>
    assertFails(updateDoc(doc(buyerDb, 'tshirt_art_print_products/catalog-stock-test'), {
      price: '1', stockQuantity: 999,
    })),
  );

  const chatId = 'printing_buyer-uid_admin-uid';
  const chatRef = doc(buyerDb, 'tshirt_art_chats', chatId);
  const chatData = {
    productId: 'combined_' + chatId,
    productName: 'T-Shirt Art Purchases',
    chatType: 'printing',
    buyerId: 'buyer-uid',
    sellerId: 'admin-uid',
    participants: ['buyer-uid', 'admin-uid'],
    offerItems: [],
    settlementBuyerConfirmed: false,
    settlementSellerConfirmed: false,
    settledOrders: [],
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
    lastMessage: 'Conversation opened',
  };
  await check('buyer can open one conversation with the official admin store', () =>
    assertSucceeds(setDoc(chatRef, chatData)),
  );
  await check('admin cannot impersonate the buyer to create a conversation', () =>
    assertFails(setDoc(doc(adminDb, 'tshirt_art_chats', 'forged-chat'), chatData)),
  );
  await check('buyer cannot open a conversation with another buyer', () =>
    assertFails(setDoc(doc(buyerDb, 'tshirt_art_chats', 'fake-store-chat'), {
      ...chatData,
      sellerId: 'buyer-two',
      participants: ['buyer-uid', 'buyer-two'],
    })),
  );
  await check('unrelated buyer cannot read this conversation', () =>
    assertFails(getDoc(doc(otherBuyerDb, 'tshirt_art_chats', chatId))),
  );
  await check('official admin can read the buyer conversation', () =>
    assertSucceeds(getDoc(doc(adminDb, 'tshirt_art_chats', chatId))),
  );

  const buyerText = doc(collection(buyerDb, 'tshirt_art_chats', chatId, 'messages'), 'buyer-text');
  const adminText = doc(collection(adminDb, 'tshirt_art_chats', chatId, 'messages'), 'admin-text');
  await check('buyer can send a text message', () =>
    assertSucceeds(setDoc(buyerText, {
      senderId: 'buyer-uid', text: 'Hello store', createdAt: serverTimestamp(),
    })),
  );
  await check('admin can reply to the buyer', () =>
    assertSucceeds(setDoc(adminText, {
      senderId: 'admin-uid', text: 'Hello buyer', createdAt: serverTimestamp(),
    })),
  );
  await check('buyer cannot forge an admin sender identity', () =>
    assertFails(setDoc(doc(buyerDb, 'tshirt_art_chats', chatId, 'messages', 'forged'), {
      senderId: 'admin-uid', text: 'Forged message', createdAt: serverTimestamp(),
    })),
  );
  await check('buyer cannot write delivered receipts', () =>
    assertFails(updateDoc(adminText, { deliveredAt: serverTimestamp() })),
  );
  await check('buyer cannot write read receipts', () =>
    assertFails(updateDoc(adminText, { readAt: serverTimestamp() })),
  );
  await check('buyer can notify the official store from inside their chat', () =>
    assertSucceeds(setDoc(doc(buyerDb, 'tshirt_art_users/admin-uid/notifications/buyer-notice'), {
      title: 'New message', message: 'Hello store', isRead: false,
      chatId, createdAt: serverTimestamp(),
    })),
  );
  await check('buyer cannot read another account private order', () =>
    assertFails(getDoc(doc(buyerDb, 'tshirt_art_products/private-order-other'))),
  );
  await check('order owner can read their own private order', () =>
    assertSucceeds(getDoc(doc(otherBuyerDb, 'tshirt_art_products/private-order-other'))),
  );
  await check('official seller can read the buyer order', () =>
    assertSucceeds(getDoc(doc(adminDb, 'tshirt_art_products/private-order-other'))),
  );

  const orderId = 'order-buyer-uid-test';
  const orderRef = doc(buyerDb, 'tshirt_art_products', orderId);
  const reservationRef = doc(buyerDb, 'tshirt_art_products', orderId, 'reservations', 'buyer-uid');
  const eventRef = doc(buyerDb, 'tshirt_art_products', orderId, 'reservations', 'buyer-uid', 'events', 'reserved');
  const projectionRef = doc(buyerDb, 'tshirt_art_chats', chatId, 'orders', 'product_' + orderId);
  const sourceProductRef = doc(buyerDb, 'tshirt_art_print_products/catalog-stock-test');
  await check('buyer checkout atomically creates private order, reservation, event and chat order while decrementing stock', () =>
    assertSucceeds(runTransaction(buyerDb, async (tx) => {
      const source = await tx.get(sourceProductRef);
      if (!source.exists()) throw new Error('Missing seeded catalog product');
      const stock = source.data().stockQuantity;
      tx.update(sourceProductRef, {
        stockQuantity: stock - 1,
        lastOrderId: orderId,
        updatedAt: serverTimestamp(),
      });
      tx.set(orderRef, {
        productType: 'print_order',
        sourcePrintProductId: 'catalog-stock-test',
        chatId,
        sellerId: 'admin-uid',
        buyerId: 'buyer-uid',
        reservedBy: 'buyer-uid',
        name: 'Test T-Shirt',
        price: '450',
        category: 'تيشيرتات',
        condition: 'New',
        description: 'Rules test item',
        paymentMethod: 'Cash on Delivery',
        imagePath: 'https://example.com/test.jpg',
        imagePaths: ['https://example.com/test.jpg'],
        status: 'Reserved',
        createdAt: serverTimestamp(),
      });
      tx.set(reservationRef, {
        productId: orderId,
        buyerId: 'buyer-uid',
        sellerId: 'admin-uid',
        chatId,
        status: 'Active',
        createdAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
      });
      tx.set(eventRef, {
        type: 'reserved',
        status: 'Active',
        productId: orderId,
        buyerId: 'buyer-uid',
        sellerId: 'admin-uid',
        actorId: 'buyer-uid',
        actorRole: 'buyer',
        occurredAt: serverTimestamp(),
      });
      tx.set(projectionRef, {
        orderId: 'product_' + orderId,
        source: 'product',
        productId: orderId,
        buyerId: 'buyer-uid',
        sellerId: 'admin-uid',
        chatId,
        itemName: 'Test T-Shirt',
        price: '450',
        imagePaths: ['https://example.com/test.jpg'],
        status: 'Reserved',
        createdAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
      });
    })),
  );

  console.log('\nFirestore permission tests passed: ' + passed.length);
} finally {
  await testEnv.cleanup();
}
