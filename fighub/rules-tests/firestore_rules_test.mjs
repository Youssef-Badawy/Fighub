import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import { deleteDoc, doc, getDoc, serverTimestamp, setDoc, updateDoc, writeBatch } from 'firebase/firestore';

const here = path.dirname(fileURLToPath(import.meta.url));
const projectId = 'demo-fighub-rules-test';
const rules = fs.readFileSync(path.resolve(here, '../firestore.rules'), 'utf8');

const env = await initializeTestEnvironment({
  projectId,
  firestore: { rules },
});

try {
  await env.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    await setDoc(doc(db, 'users/admin-1'), { role: 'admin' });
    await setDoc(doc(db, 'print_businesses/admin-1'), {
      ownerId: 'admin-1',
      name: 'FigHub official catalog',
      active: true,
    });
    await setDoc(doc(db, 'users/not-admin'), { role: 'user' });
    await setDoc(doc(db, 'print_businesses/not-admin'), {
      ownerId: 'not-admin',
      name: 'Regular seller',
      active: true,
    });
    await setDoc(doc(db, 'products/product-1'), {
      sellerId: 'not-admin',
      name: 'Test product',
      status: 'Available',
    });
    await setDoc(doc(db, 'products/ledger-product'), {
      sellerId: 'not-admin',
      name: 'Ledger test product',
      price: '250',
      status: 'Available',
      reservedBy: null,
    });
    await setDoc(doc(db, 'chats/products_customer-1_not-admin'), {
      buyerId: 'customer-1',
      sellerId: 'not-admin',
      participants: ['customer-1', 'not-admin'],
      chatType: 'ordinary',
      offerItems: [],
      settlementBuyerConfirmed: false,
      settlementSellerConfirmed: false,
      settledOrders: [],
    });
    await setDoc(
      doc(db, 'chats/products_customer-1_not-admin/messages/seller-message'),
      {
        senderId: 'not-admin',
        text: 'Original seller message',
        createdAt: new Date(),
      },
    );
    await setDoc(doc(db, 'products/legacy-anonymous-product'), {
      sellerId: 'anonymous-1',
      name: 'Legacy anonymous listing',
      status: 'Available',
    });
    await setDoc(doc(db, 'products/deleted-product'), {
      sellerId: 'not-admin',
      name: 'Hidden product awaiting cleanup',
      status: 'Available',
      isDeleted: true,
      cleanupPending: true,
    });
    await setDoc(doc(db, 'products/reserved-product'), {
      sellerId: 'not-admin',
      name: 'Reserved product',
      status: 'Reserved',
      reservedBy: 'customer-1',
    });
    await setDoc(doc(db, 'products/reserved-owner-edit'), {
      sellerId: 'not-admin',
      name: 'Reserved owner edit test',
      price: '250',
      status: 'Reserved',
      reservedBy: 'customer-1',
    });
    await setDoc(doc(db, 'products/reserved-delete-product'), {
      sellerId: 'not-admin',
      name: 'Reserved product must not be soft-deleted',
      status: 'Reserved',
      reservedBy: 'customer-1',
    });
    await setDoc(doc(db, 'products/seller-editable'), {
      sellerId: 'not-admin',
      name: 'Seller editable product',
      price: '250',
      status: 'Available',
      reservedBy: null,
    });
    await setDoc(doc(db, 'products/other-seller-reserved'), {
      sellerId: 'other-seller',
      name: 'Another seller reserved product',
      status: 'Reserved',
      reservedBy: 'customer-1',
    });
    await setDoc(doc(db, 'offers/other-seller-offer'), {
      sellerId: 'other-seller',
      title: 'Another seller offer',
    });
    await setDoc(doc(db, 'offers/other-seller-offer/items/item-1'), {
      name: 'Reserved offer item',
      status: 'Reserved',
      reservedBy: 'customer-1',
    });
    await setDoc(doc(db, 'offers/other-seller-offer/items/item-1/reservations/customer-1'), {
      userId: 'customer-1',
      status: 'Active',
    });
    await setDoc(doc(db, 'offers/offer-1'), {
      sellerId: 'not-admin',
      title: 'Test offer',
    });
    await setDoc(doc(db, 'offers/offer-1/items/item-1'), {
      name: 'Test offer item',
      price: '100',
      imagePaths: [],
      status: 'Available',
      reservedBy: null,
    });
    await setDoc(doc(db, 'offers/sale-offer'), {
      sellerId: 'not-admin',
      title: 'Offer sale test',
    });
    await setDoc(doc(db, 'offers/sale-offer/items/sale-item'), {
      name: 'Sale offer item',
      price: '350',
      status: 'Reserved',
      reservedBy: 'customer-1',
    });
    await setDoc(doc(
      db,
      'offers/sale-offer/items/sale-item/reservations/customer-1',
    ), {
      userId: 'customer-1',
      offerId: 'sale-offer',
      itemId: 'sale-item',
      status: 'Active',
    });
    await setDoc(doc(db, 'chats/offers_customer-1_not-admin'), {
      buyerId: 'customer-1',
      sellerId: 'not-admin',
      participants: ['customer-1', 'not-admin'],
      chatType: 'offers',
      offerItems: [{
        source: 'offer',
        offerId: 'sale-offer',
        itemId: 'sale-item',
        itemName: 'Sale offer item',
        price: '350',
        imagePaths: [],
        reservedBy: 'customer-1',
        status: 'Reserved',
      }],
      settlementBuyerConfirmed: false,
      settlementSellerConfirmed: false,
      settledOrders: [],
    });
    await setDoc(doc(db, 'print_products/print-1'), {
      sellerId: 'not-admin',
      name: 'Test print',
      price: '200',
      category: 'تيشيرتات',
      description: '',
      imageUrl: '',
      stockQuantity: 5,
      active: true,
    });
    await setDoc(doc(db, 'chats/anonymous-chat'), {
      buyerId: 'registered-buyer',
      sellerId: 'registered-seller',
      participants: ['registered-buyer', 'registered-seller'],
      chatType: 'ordinary',
      offerItems: [],
    });
  });

  const request = {
    companyId: 'admin-1',
    companyName: 'FigHub official catalog',
    customerId: 'customer-1',
    customerName: 'Test customer',
    category: 'تيشيرتات',
    notes: 'Text-only design request',
    imageUrl: '',
    status: 'new',
  };

  const registeredCustomer = env.authenticatedContext('customer-1', {
    firebase: { sign_in_provider: 'password' },
  }).firestore();

  // Chat identity and participant membership are immutable to both parties.
  const ordinaryChatRef = doc(
    registeredCustomer,
    'chats/products_customer-1_not-admin',
  );
  await assertFails(updateDoc(ordinaryChatRef, {
    sellerId: 'attacker-account',
  }));
  await assertFails(updateDoc(ordinaryChatRef, {
    buyerId: 'attacker-account',
  }));
  await assertFails(updateDoc(ordinaryChatRef, {
    participants: ['customer-1', 'attacker-account'],
  }));
  await assertFails(updateDoc(ordinaryChatRef, {
    chatType: 'offers',
  }));

  const unrelatedUser = env.authenticatedContext('unrelated-user', {
    firebase: { sign_in_provider: 'password' },
  }).firestore();
  await assertFails(updateDoc(
    doc(unrelatedUser, 'chats/products_customer-1_not-admin'),
    { lastMessage: 'forged message preview' },
  ));

  // Message sender identity is bound at creation; recipients may only
  // advance delivery/read timestamps and cannot rewrite or delete messages.
  await assertSucceeds(setDoc(
    doc(
      registeredCustomer,
      'chats/products_customer-1_not-admin/messages/customer-message',
    ),
    {
      senderId: 'customer-1',
      text: 'Valid buyer message',
      createdAt: serverTimestamp(),
    },
  ));
  await assertFails(setDoc(
    doc(
      registeredCustomer,
      'chats/products_customer-1_not-admin/messages/forged-message',
    ),
    {
      senderId: 'not-admin',
      text: 'Forged sender identity',
      createdAt: serverTimestamp(),
    },
  ));
  const sellerMessageRef = doc(
    registeredCustomer,
    'chats/products_customer-1_not-admin/messages/seller-message',
  );
  await assertFails(updateDoc(sellerMessageRef, {
    text: 'Recipient changed message content',
  }));
  await assertSucceeds(updateDoc(sellerMessageRef, {
    deliveredAt: serverTimestamp(),
  }));
  await assertSucceeds(updateDoc(sellerMessageRef, {
    readAt: serverTimestamp(),
  }));
  await assertFails(deleteDoc(sellerMessageRef));
  await assertSucceeds(deleteDoc(doc(
    registeredCustomer,
    'chats/products_customer-1_not-admin/messages/customer-message',
  )));

  // Ordinary reservation ledger, normalized order, source product, and chat
  // projection must be committed together.
  const ledgerReservation = writeBatch(registeredCustomer);
  const ledgerProductRef = doc(registeredCustomer, 'products/ledger-product');
  const ledgerChatRef = doc(registeredCustomer, 'chats/products_customer-1_not-admin');
  const ledgerReservationRef = doc(
    registeredCustomer,
    'products/ledger-product/reservations/customer-1',
  );
  const ledgerOrderRef = doc(
    registeredCustomer,
    'chats/products_customer-1_not-admin/orders/product_ledger-product',
  );
  const ledgerSaleRef = doc(
    registeredCustomer,
    'chats/products_customer-1_not-admin/sales/product_ledger-product',
  );
  const ledgerEventRef = doc(
    registeredCustomer,
    'products/ledger-product/reservations/customer-1/events/reserve-event',
  );
  const ledgerItem = {
    source: 'product',
    productId: 'ledger-product',
    itemId: 'ledger-product',
    itemName: 'Ledger test product',
    price: '250',
    imagePaths: [],
    reservedBy: 'customer-1',
    status: 'Reserved',
  };
  ledgerReservation.update(ledgerProductRef, {
    status: 'Reserved',
    reservedBy: 'customer-1',
    reservedAt: serverTimestamp(),
  });
  ledgerReservation.update(ledgerChatRef, {
    offerItems: [ledgerItem],
    updatedAt: serverTimestamp(),
  });
  ledgerReservation.set(ledgerReservationRef, {
    productId: 'ledger-product',
    buyerId: 'customer-1',
    sellerId: 'not-admin',
    chatId: 'products_customer-1_not-admin',
    status: 'Active',
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
  });
  ledgerReservation.set(ledgerOrderRef, {
    orderId: 'product_ledger-product',
    source: 'product',
    productId: 'ledger-product',
    buyerId: 'customer-1',
    sellerId: 'not-admin',
    chatId: 'products_customer-1_not-admin',
    itemName: 'Ledger test product',
    price: '250',
    imagePaths: [],
    status: 'Reserved',
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
  });
  ledgerReservation.set(ledgerEventRef, {
    type: 'reserved',
    status: 'Active',
    productId: 'ledger-product',
    buyerId: 'customer-1',
    sellerId: 'not-admin',
    actorId: 'customer-1',
    actorRole: 'buyer',
    occurredAt: serverTimestamp(),
  });
  await assertSucceeds(ledgerReservation.commit());

  await assertFails(
    updateDoc(ledgerEventRef, { status: 'Cancelled' }),
  );
  await assertFails(deleteDoc(ledgerEventRef));

  const ledgerCancel = writeBatch(registeredCustomer);
  ledgerCancel.update(ledgerProductRef, {
    status: 'Available',
    reservedBy: null,
    reservedAt: null,
    updatedAt: serverTimestamp(),
  });
  ledgerCancel.update(ledgerChatRef, {
    offerItems: [{ ...ledgerItem, status: 'Cancelled' }],
    updatedAt: serverTimestamp(),
  });
  ledgerCancel.update(ledgerReservationRef, {
    status: 'Cancelled',
    updatedAt: serverTimestamp(),
  });
  ledgerCancel.update(ledgerOrderRef, {
    status: 'Cancelled',
    updatedAt: serverTimestamp(),
  });
  ledgerCancel.set(doc(
    registeredCustomer,
    'products/ledger-product/reservations/customer-1/events/cancel-event',
  ), {
    type: 'cancelled',
    status: 'Cancelled',
    productId: 'ledger-product',
    buyerId: 'customer-1',
    sellerId: 'not-admin',
    actorId: 'customer-1',
    actorRole: 'buyer',
    occurredAt: serverTimestamp(),
  });
  await assertSucceeds(ledgerCancel.commit());

  // A cancelled reservation can be rebooked by the buyer, then settled only
  // by the seller while product, ledger, order, event, and chat stay atomic.
  const ledgerRebook = writeBatch(registeredCustomer);
  ledgerRebook.update(ledgerProductRef, {
    status: 'Reserved',
    reservedBy: 'customer-1',
    reservedAt: serverTimestamp(),
  });
  ledgerRebook.update(ledgerChatRef, {
    offerItems: [ledgerItem],
    updatedAt: serverTimestamp(),
  });
  ledgerRebook.update(ledgerReservationRef, {
    status: 'Active',
    updatedAt: serverTimestamp(),
  });
  ledgerRebook.update(ledgerOrderRef, {
    status: 'Reserved',
    updatedAt: serverTimestamp(),
  });
  ledgerRebook.set(doc(
    registeredCustomer,
    'products/ledger-product/reservations/customer-1/events/rebook-event',
  ), {
    type: 'reserved',
    status: 'Active',
    productId: 'ledger-product',
    buyerId: 'customer-1',
    sellerId: 'not-admin',
    actorId: 'customer-1',
    actorRole: 'buyer',
    occurredAt: serverTimestamp(),
  });
  await assertSucceeds(ledgerRebook.commit());

  const ledgerSeller = env.authenticatedContext('not-admin', {
    firebase: { sign_in_provider: 'password' },
  }).firestore();
  const ledgerSettle = writeBatch(ledgerSeller);
  ledgerSettle.update(doc(ledgerSeller, 'products/ledger-product'), {
    status: 'Sold',
    soldTo: 'customer-1',
    soldAt: serverTimestamp(),
  });
  ledgerSettle.update(doc(
    ledgerSeller,
    'products/ledger-product/reservations/customer-1',
  ), {
    status: 'Settled',
    updatedAt: serverTimestamp(),
  });
  ledgerSettle.update(doc(
    ledgerSeller,
    'chats/products_customer-1_not-admin/orders/product_ledger-product',
  ), {
    status: 'Settled',
    updatedAt: serverTimestamp(),
  });
  ledgerSettle.update(doc(
    ledgerSeller,
    'chats/products_customer-1_not-admin',
  ), {
    offerItems: [{ ...ledgerItem, status: 'Settled', soldTo: 'customer-1' }],
    settledOrders: [{
      items: [{ ...ledgerItem, status: 'Settled', soldTo: 'customer-1' }],
      buyerId: 'customer-1',
      sellerId: 'not-admin',
      chatType: 'ordinary',
    }],
    updatedAt: serverTimestamp(),
  });
  ledgerSettle.set(doc(
    ledgerSeller,
    'products/ledger-product/reservations/customer-1/events/settle-event',
  ), {
    type: 'settled',
    status: 'Settled',
    productId: 'ledger-product',
    buyerId: 'customer-1',
    sellerId: 'not-admin',
    actorId: 'not-admin',
    actorRole: 'seller',
    occurredAt: serverTimestamp(),
  });
  ledgerSettle.set(doc(
    ledgerSeller,
    'chats/products_customer-1_not-admin/sales/product_ledger-product',
  ), {
    saleId: 'product_ledger-product',
    source: 'product',
    productId: 'ledger-product',
    orderId: 'product_ledger-product',
    buyerId: 'customer-1',
    sellerId: 'not-admin',
    chatId: 'products_customer-1_not-admin',
    itemName: 'Ledger test product',
    price: '250',
    imagePaths: [],
    status: 'Settled',
    soldAt: serverTimestamp(),
    createdAt: serverTimestamp(),
  });
  await assertSucceeds(ledgerSettle.commit());
  await assertFails(updateDoc(ledgerSaleRef, { status: 'Cancelled' }));
  await assertFails(deleteDoc(ledgerSaleRef));

  // Only the designated admin may publish or modify the official catalog marker.
  await assertFails(
    setDoc(doc(registeredCustomer, 'print_businesses/customer-official'), {
      ownerId: 'customer-1',
      name: 'Forged official catalog',
      active: true,
      officialCatalog: true,
    }),
  );
  const adminDb = env.authenticatedContext('admin-1', {
    firebase: { sign_in_provider: 'password' },
  }).firestore();
  await assertSucceeds(
    updateDoc(doc(adminDb, 'print_businesses/admin-1'), {
      officialCatalog: true,
      updatedAt: serverTimestamp(),
    }),
  );

  const anonymousDb = env.authenticatedContext('anonymous-business', {
    firebase: { sign_in_provider: 'anonymous' },
  }).firestore();
  await assertFails(
    setDoc(doc(anonymousDb, 'print_businesses/anonymous-business'), {
      ownerId: 'anonymous-business',
      name: 'Anonymous shop',
      active: true,
    }),
  );

  // Registered businesses can create and maintain their own 3D Printing profile.
  await assertSucceeds(
    setDoc(doc(registeredCustomer, 'print_businesses/customer-1'), {
      ownerId: 'customer-1',
      name: 'Customer Print Shop',
      phone: '01000000000',
      description: 'Registered print business',
      active: true,
      createdAt: serverTimestamp(),
      updatedAt: serverTimestamp(),
    }),
  );

  await assertFails(
    updateDoc(doc(registeredCustomer, 'print_businesses/customer-1'), {
      officialCatalog: true,
      updatedAt: serverTimestamp(),
    }),
  );
  await assertSucceeds(
    updateDoc(doc(registeredCustomer, 'print_businesses/customer-1'), {
      name: 'Updated Print Shop',
      phone: '01000000001',
      description: 'Updated description',
      active: true,
      updatedAt: serverTimestamp(),
    }),
  );
  await assertFails(
    updateDoc(doc(registeredCustomer, 'print_businesses/customer-1'), {
      ownerId: 'someone-else',
    }),
  );

  await assertSucceeds(
    setDoc(doc(registeredCustomer, 'print_design_requests/text-only'), request),
  );

  // Design requests are private to their customer and destination company.
  const unrelatedCustomer = env.authenticatedContext('customer-2', {
    firebase: { sign_in_provider: 'password' },
  }).firestore();
  await assertFails(
    getDoc(doc(unrelatedCustomer, 'print_design_requests/text-only')),
  );
  await assertSucceeds(
    getDoc(doc(adminDb, 'print_design_requests/text-only')),
  );
  await assertSucceeds(
    setDoc(doc(registeredCustomer, 'products/registered-product'), {
      sellerId: 'customer-1',
      name: 'Registered listing',
    }),
  );
  await assertSucceeds(
    setDoc(doc(registeredCustomer, 'offers/registered-offer'), {
      sellerId: 'customer-1',
      title: 'Registered offer',
    }),
  );

  // Offer reservation and its immutable lifecycle event must commit together.
  const offerReserveBatch = writeBatch(registeredCustomer);
  offerReserveBatch.update(
    doc(registeredCustomer, 'offers/offer-1/items/item-1'),
    {
      status: 'Reserved',
      reservedBy: 'customer-1',
      reservedAt: serverTimestamp(),
      waitingUsers: [],
    },
  );
  offerReserveBatch.set(
    doc(registeredCustomer, 'offers/offer-1/items/item-1/reservations/customer-1'),
    {
      userId: 'customer-1',
      offerId: 'offer-1',
      itemId: 'item-1',
      status: 'Active',
      createdAt: serverTimestamp(),
      cancelledAt: null,
    },
  );
  offerReserveBatch.set(
    doc(registeredCustomer, 'offers/offer-1/items/item-1/reservations/customer-1/events/reserve-event'),
    {
      type: 'reserved',
      status: 'Active',
      offerId: 'offer-1',
      itemId: 'item-1',
      userId: 'customer-1',
      actorId: 'customer-1',
      occurredAt: serverTimestamp(),
    },
  );
  offerReserveBatch.update(
    doc(registeredCustomer, 'chats/offers_customer-1_not-admin'),
    {
      offerItems: [
        {
          source: 'offer',
          offerId: 'sale-offer',
          itemId: 'sale-item',
          itemName: 'Sale offer item',
          price: '350',
          imagePaths: [],
          reservedBy: 'customer-1',
          status: 'Reserved',
        },
        {
          source: 'offer',
          offerId: 'offer-1',
          itemId: 'item-1',
          itemName: 'Test offer item',
          price: '100',
          imagePaths: [],
          reservedBy: 'customer-1',
          status: 'Reserved',
        },
      ],
      settlementBuyerConfirmed: false,
      settlementSellerConfirmed: false,
      updatedAt: serverTimestamp(),
      lastMessage: 'تم حجز Test offer item',
    },
  );
  offerReserveBatch.set(
    doc(registeredCustomer, 'chats/offers_customer-1_not-admin/orders/offer_offer-1_item-1'),
    {
      orderId: 'offer_offer-1_item-1',
      source: 'offer',
      offerId: 'offer-1',
      itemId: 'item-1',
      buyerId: 'customer-1',
      sellerId: 'not-admin',
      chatId: 'offers_customer-1_not-admin',
      itemName: 'Test offer item',
      price: '100',
      imagePaths: [],
      status: 'Reserved',
      createdAt: serverTimestamp(),
      updatedAt: serverTimestamp(),
    },
  );
  offerReserveBatch.set(
    doc(registeredCustomer, 'chats/offers_customer-1_not-admin/orders/offer_offer-1_item-1/events/reserve-event'),
    {
      orderId: 'offer_offer-1_item-1',
      source: 'offer',
      offerId: 'offer-1',
      itemId: 'item-1',
      buyerId: 'customer-1',
      sellerId: 'not-admin',
      chatId: 'offers_customer-1_not-admin',
      type: 'reserved',
      status: 'Reserved',
      actorId: 'customer-1',
      actorRole: 'buyer',
      occurredAt: serverTimestamp(),
    },
  );
  await assertSucceeds(offerReserveBatch.commit());
  await assertSucceeds(
    getDoc(doc(registeredCustomer, 'chats/offers_customer-1_not-admin')),
  );
  await assertFails(
    updateDoc(
      doc(registeredCustomer, 'chats/offers_customer-1_not-admin/orders/offer_offer-1_item-1/events/reserve-event'),
      { status: 'Cancelled' },
    ),
  );
  await assertFails(
    deleteDoc(
      doc(registeredCustomer, 'chats/offers_customer-1_not-admin/orders/offer_offer-1_item-1/events/reserve-event'),
    ),
  );
  await assertFails(
    updateDoc(
      doc(registeredCustomer, 'offers/offer-1/items/item-1/reservations/customer-1/events/reserve-event'),
      { type: 'forged' },
    ),
  );
  await assertFails(
    deleteDoc(
      doc(registeredCustomer, 'offers/offer-1/items/item-1/reservations/customer-1/events/reserve-event'),
    ),
  );

  // A waiting buyer can leave the queue without changing the current buyer's
  // reservation, and the cancellation event is committed atomically.
  const waitingCustomer = env.authenticatedContext('customer-2', {
    firebase: { sign_in_provider: 'password' },
  }).firestore();
  const waitlistBatch = writeBatch(waitingCustomer);
  waitlistBatch.update(
    doc(waitingCustomer, 'offers/offer-1/items/item-1'),
    { waitingUsers: ['customer-2'] },
  );
  waitlistBatch.set(
    doc(waitingCustomer, 'offers/offer-1/items/item-1/reservations/customer-2'),
    {
      userId: 'customer-2',
      offerId: 'offer-1',
      itemId: 'item-1',
      status: 'Waiting',
      createdAt: serverTimestamp(),
      cancelledAt: null,
    },
  );
  waitlistBatch.set(
    doc(waitingCustomer, 'offers/offer-1/items/item-1/reservations/customer-2/events/wait-event'),
    {
      type: 'waitlisted',
      status: 'Waiting',
      offerId: 'offer-1',
      itemId: 'item-1',
      userId: 'customer-2',
      actorId: 'customer-2',
      occurredAt: serverTimestamp(),
    },
  );
  await assertSucceeds(waitlistBatch.commit());

  const leaveWaitlistBatch = writeBatch(waitingCustomer);
  leaveWaitlistBatch.update(
    doc(waitingCustomer, 'offers/offer-1/items/item-1'),
    { waitingUsers: [] },
  );
  leaveWaitlistBatch.update(
    doc(waitingCustomer, 'offers/offer-1/items/item-1/reservations/customer-2'),
    { status: 'Cancelled', cancelledAt: serverTimestamp() },
  );
  leaveWaitlistBatch.set(
    doc(waitingCustomer, 'offers/offer-1/items/item-1/reservations/customer-2/events/leave-event'),
    {
      type: 'waitlist_cancelled',
      status: 'Cancelled',
      offerId: 'offer-1',
      itemId: 'item-1',
      userId: 'customer-2',
      actorId: 'customer-2',
      occurredAt: serverTimestamp(),
    },
  );
  await assertSucceeds(leaveWaitlistBatch.commit());
  await assertFails(
    updateDoc(
      doc(waitingCustomer, 'offers/offer-1/items/item-1/reservations/customer-2/events/leave-event'),
      { type: 'forged' },
    ),
  );

  // Claiming the first waitlisted buyer must atomically reserve the source
  // item, activate the existing reservation, append its event, and create the
  // directional offers chat.
  await env.withSecurityRulesDisabled(async (context) => {
    const fixtureDb = context.firestore();
    await setDoc(
      doc(fixtureDb, 'offers/offer-1/items/claim-item'),
      {
        name: 'Waitlisted offer item',
        price: '275',
        status: 'Available',
        reservedBy: null,
        waitingUsers: ['customer-2'],
      },
    );
    await setDoc(
      doc(fixtureDb, 'offers/offer-1/items/claim-item/reservations/customer-2'),
      {
        userId: 'customer-2',
        offerId: 'offer-1',
        itemId: 'claim-item',
        status: 'Waiting',
        createdAt: new Date(),
        cancelledAt: null,
      },
    );
  });
  const claimCustomer = env.authenticatedContext('customer-2', {
    firebase: { sign_in_provider: 'password' },
  }).firestore();
  const claimBatch = writeBatch(claimCustomer);
  claimBatch.update(
    doc(claimCustomer, 'offers/offer-1/items/claim-item'),
    {
      status: 'Reserved',
      reservedBy: 'customer-2',
      reservedAt: serverTimestamp(),
      waitingUsers: [],
    },
  );
  claimBatch.update(
    doc(claimCustomer, 'offers/offer-1/items/claim-item/reservations/customer-2'),
    { status: 'Active', cancelledAt: null },
  );
  claimBatch.set(
    doc(claimCustomer, 'offers/offer-1/items/claim-item/reservations/customer-2/events/claim-event'),
    {
      type: 'claimed',
      status: 'Active',
      offerId: 'offer-1',
      itemId: 'claim-item',
      userId: 'customer-2',
      actorId: 'customer-2',
      occurredAt: serverTimestamp(),
    },
  );
  claimBatch.set(
    doc(claimCustomer, 'chats/offers_customer-2_not-admin/orders/offer_offer-1_claim-item'),
    {
      orderId: 'offer_offer-1_claim-item',
      source: 'offer',
      offerId: 'offer-1',
      itemId: 'claim-item',
      buyerId: 'customer-2',
      sellerId: 'not-admin',
      chatId: 'offers_customer-2_not-admin',
      itemName: 'Waitlisted offer item',
      price: '275',
      imagePaths: [],
      status: 'Reserved',
      createdAt: serverTimestamp(),
      updatedAt: serverTimestamp(),
    },
  );
  claimBatch.set(
    doc(claimCustomer, 'chats/offers_customer-2_not-admin'),
    {
      productId: 'combined_offers_customer-2_not-admin',
      productName: 'حساب مشتريات العروض',
      chatType: 'offers',
      buyerId: 'customer-2',
      sellerId: 'not-admin',
      participants: ['customer-2', 'not-admin'],
      offerItems: [{
        source: 'offer',
        offerId: 'offer-1',
        itemId: 'claim-item',
        itemName: 'Waitlisted offer item',
        price: '275',
        imagePaths: [],
        reservedBy: 'customer-2',
        status: 'Reserved',
      }],
      settlementBuyerConfirmed: false,
      settlementSellerConfirmed: false,
      settledOrders: [],
      createdAt: serverTimestamp(),
      updatedAt: serverTimestamp(),
      lastMessage: 'تم حجز Waitlisted offer item',
    },
  );
  claimBatch.set(
    doc(claimCustomer, 'chats/offers_customer-2_not-admin/orders/offer_offer-1_claim-item/events/claim-event'),
    {
      orderId: 'offer_offer-1_claim-item',
      source: 'offer',
      offerId: 'offer-1',
      itemId: 'claim-item',
      buyerId: 'customer-2',
      sellerId: 'not-admin',
      chatId: 'offers_customer-2_not-admin',
      type: 'claimed',
      status: 'Reserved',
      actorId: 'customer-2',
      actorRole: 'buyer',
      occurredAt: serverTimestamp(),
    },
  );
  await assertSucceeds(claimBatch.commit());
  await assertSucceeds(
    getDoc(doc(claimCustomer, 'chats/offers_customer-2_not-admin')),
  );

  // Active offer cancellation releases the source item, closes the buyer
  // reservation, writes an immutable event, and marks the matching chat item
  // cancelled in one atomic batch.
  const cancelOfferBatch = writeBatch(registeredCustomer);
  const activeOfferChatRef = doc(
    registeredCustomer,
    'chats/offers_customer-1_not-admin',
  );
  cancelOfferBatch.update(activeOfferChatRef, {
    offerItems: [{
      source: 'offer',
      offerId: 'offer-1',
      itemId: 'item-1',
      itemName: 'Test offer item',
      price: '100',
      imagePaths: [],
      reservedBy: 'customer-1',
      status: 'Cancelled',
    }],
    settlementBuyerConfirmed: false,
    settlementSellerConfirmed: false,
    updatedAt: serverTimestamp(),
  });
  cancelOfferBatch.update(
    doc(registeredCustomer, 'offers/offer-1/items/item-1'),
    {
      status: 'Available',
      reservedBy: null,
      reservedAt: null,
      waitingUsers: [],
    },
  );
  cancelOfferBatch.update(
    doc(registeredCustomer, 'offers/offer-1/items/item-1/reservations/customer-1'),
    { status: 'Cancelled', cancelledAt: serverTimestamp() },
  );
  cancelOfferBatch.update(activeOfferChatRef, {
    offerItems: [{
      source: 'offer',
      offerId: 'offer-1',
      itemId: 'item-1',
      itemName: 'Test offer item',
      price: '100',
      imagePaths: [],
      reservedBy: 'customer-1',
      status: 'Cancelled',
    }],
    settlementBuyerConfirmed: false,
    settlementSellerConfirmed: false,
    updatedAt: serverTimestamp(),
  });
  cancelOfferBatch.update(
    doc(registeredCustomer, 'chats/offers_customer-1_not-admin/orders/offer_offer-1_item-1'),
    { status: 'Cancelled', updatedAt: serverTimestamp() },
  );
  cancelOfferBatch.set(
    doc(registeredCustomer, 'chats/offers_customer-1_not-admin/orders/offer_offer-1_item-1/events/cancel-event'),
    {
      orderId: 'offer_offer-1_item-1',
      source: 'offer',
      offerId: 'offer-1',
      itemId: 'item-1',
      buyerId: 'customer-1',
      sellerId: 'not-admin',
      chatId: 'offers_customer-1_not-admin',
      type: 'cancelled',
      status: 'Cancelled',
      actorId: 'customer-1',
      actorRole: 'buyer',
      occurredAt: serverTimestamp(),
    },
  );
  cancelOfferBatch.set(
    doc(
      registeredCustomer,
      'offers/offer-1/items/item-1/reservations/customer-1/events/cancel-event',
    ),
    {
      type: 'cancelled',
      status: 'Cancelled',
      offerId: 'offer-1',
      itemId: 'item-1',
      userId: 'customer-1',
      actorId: 'customer-1',
      occurredAt: serverTimestamp(),
    },
  );
  await assertSucceeds(cancelOfferBatch.commit());
  await assertFails(
    updateDoc(
      doc(
        registeredCustomer,
        'offers/offer-1/items/item-1/reservations/customer-1/events/cancel-event',
      ),
      { type: 'forged' },
    ),
  );

  // Rebooking the same buyer must reactivate the source reservation and
  // normalized order together, with a new immutable rebook event.
  const offerRebookBatch = writeBatch(registeredCustomer);
  offerRebookBatch.update(
    doc(registeredCustomer, 'offers/offer-1/items/item-1'),
    {
      status: 'Reserved',
      reservedBy: 'customer-1',
      reservedAt: serverTimestamp(),
      waitingUsers: [],
    },
  );
  offerRebookBatch.update(
    doc(registeredCustomer, 'offers/offer-1/items/item-1/reservations/customer-1'),
    { status: 'Active', cancelledAt: null },
  );
  offerRebookBatch.update(
    doc(registeredCustomer, 'chats/offers_customer-1_not-admin'),
    {
      offerItems: [
        {
          source: 'offer',
          offerId: 'sale-offer',
          itemId: 'sale-item',
          itemName: 'Sale offer item',
          price: '350',
          imagePaths: [],
          reservedBy: 'customer-1',
          status: 'Reserved',
        },
        {
          source: 'offer',
          offerId: 'offer-1',
          itemId: 'item-1',
          itemName: 'Test offer item',
          price: '100',
          imagePaths: [],
          reservedBy: 'customer-1',
          status: 'Reserved',
        },
      ],
      settlementBuyerConfirmed: false,
      settlementSellerConfirmed: false,
      updatedAt: serverTimestamp(),
    },
  );
  offerRebookBatch.update(
    doc(registeredCustomer, 'chats/offers_customer-1_not-admin/orders/offer_offer-1_item-1'),
    { status: 'Reserved', updatedAt: serverTimestamp() },
  );
  offerRebookBatch.set(
    doc(registeredCustomer, 'chats/offers_customer-1_not-admin/orders/offer_offer-1_item-1/events/rebook-event'),
    {
      orderId: 'offer_offer-1_item-1',
      source: 'offer',
      offerId: 'offer-1',
      itemId: 'item-1',
      buyerId: 'customer-1',
      sellerId: 'not-admin',
      chatId: 'offers_customer-1_not-admin',
      type: 'rebooked',
      status: 'Reserved',
      actorId: 'customer-1',
      actorRole: 'buyer',
      occurredAt: serverTimestamp(),
    },
  );
  await assertSucceeds(offerRebookBatch.commit());

  // The offer owner can cancel an active reservation only when the source
  // item, buyer ledger, normalized order, immutable events, and chat projection
  // all transition together.
  const registeredOfferSeller = env.authenticatedContext('not-admin', {
    firebase: { sign_in_provider: 'password' },
  }).firestore();
  const sellerCancelBatch = writeBatch(registeredOfferSeller);
  sellerCancelBatch.update(
    doc(registeredOfferSeller, 'offers/offer-1/items/item-1'),
    { status: 'Available', reservedBy: null, reservedAt: null },
  );
  sellerCancelBatch.update(
    doc(registeredOfferSeller, 'offers/offer-1/items/item-1/reservations/customer-1'),
    { status: 'Cancelled', cancelledAt: serverTimestamp() },
  );
  sellerCancelBatch.update(
    doc(registeredOfferSeller, 'chats/offers_customer-1_not-admin'),
    {
      offerItems: [
        {
          source: 'offer',
          offerId: 'sale-offer',
          itemId: 'sale-item',
          itemName: 'Sale offer item',
          price: '350',
          imagePaths: [],
          reservedBy: 'customer-1',
          status: 'Reserved',
        },
        {
          source: 'offer',
          offerId: 'offer-1',
          itemId: 'item-1',
          itemName: 'Test offer item',
          price: '100',
          imagePaths: [],
          reservedBy: 'customer-1',
          status: 'Cancelled',
        },
      ],
      settlementBuyerConfirmed: false,
      settlementSellerConfirmed: false,
      updatedAt: serverTimestamp(),
    },
  );
  sellerCancelBatch.update(
    doc(registeredOfferSeller, 'chats/offers_customer-1_not-admin/orders/offer_offer-1_item-1'),
    { status: 'Cancelled', updatedAt: serverTimestamp() },
  );
  sellerCancelBatch.set(
    doc(registeredOfferSeller, 'offers/offer-1/items/item-1/reservations/customer-1/events/seller-cancel-event'),
    {
      type: 'cancelled',
      status: 'Cancelled',
      offerId: 'offer-1',
      itemId: 'item-1',
      userId: 'customer-1',
      actorId: 'not-admin',
      actorRole: 'seller',
      occurredAt: serverTimestamp(),
    },
  );
  sellerCancelBatch.set(
    doc(registeredOfferSeller, 'chats/offers_customer-1_not-admin/orders/offer_offer-1_item-1/events/seller-cancel-event'),
    {
      orderId: 'offer_offer-1_item-1',
      source: 'offer',
      offerId: 'offer-1',
      itemId: 'item-1',
      buyerId: 'customer-1',
      sellerId: 'not-admin',
      chatId: 'offers_customer-1_not-admin',
      type: 'cancelled',
      status: 'Cancelled',
      actorId: 'not-admin',
      actorRole: 'seller',
      occurredAt: serverTimestamp(),
    },
  );
  await assertSucceeds(sellerCancelBatch.commit());
  await assertFails(
    updateDoc(
      doc(registeredOfferSeller, 'offers/other-seller-offer/items/item-1'),
      { status: 'Available', reservedBy: null, reservedAt: null },
    ),
  );

  // A customer cannot decrement company stock without creating the
  // corresponding order and updating the buyer/seller printing chat.
  await assertFails(
    updateDoc(doc(registeredCustomer, 'print_products/print-1'), {
      stockQuantity: 4,
      lastOrderId: 'missing-order',
      updatedAt: new Date(),
    }),
  );

  // Stock decrement must reject a buyer-supplied price that differs from the catalog.
  const forgedPrintPurchaseBatch = writeBatch(registeredCustomer);
  forgedPrintPurchaseBatch.update(doc(registeredCustomer, 'print_products/print-1'), {
    stockQuantity: 4,
    lastOrderId: 'forged-print-order',
    updatedAt: new Date(),
  });
  forgedPrintPurchaseBatch.set(doc(registeredCustomer, 'products/forged-print-order'), {
    productType: 'print_order',
    sourcePrintProductId: 'print-1',
    chatId: 'printing_customer-1_not-admin',
    sellerId: 'not-admin',
    buyerId: 'customer-1',
    reservedBy: 'customer-1',
    status: 'Reserved',
    name: 'Test print',
    price: '1',
    category: 'تيشيرتات',
    condition: 'New',
    description: '',
    paymentMethod: 'Cash on Delivery',
    imagePath: '',
    imagePaths: [],
  });
  forgedPrintPurchaseBatch.set(doc(
    registeredCustomer,
    'chats/printing_customer-1_not-admin',
  ), {
    productId: 'combined_printing_customer-1_not-admin',
    productName: 'حساب مشتريات الطباعة',
    chatType: 'printing',
    buyerId: 'customer-1',
    sellerId: 'not-admin',
    participants: ['customer-1', 'not-admin'],
    offerItems: [{
      source: 'product',
      productId: 'forged-print-order',
      itemId: 'forged-print-order',
      itemName: 'Test print',
      price: '1',
      imagePaths: [],
      reservedBy: 'customer-1',
      status: 'Reserved',
    }],
    settlementBuyerConfirmed: false,
    settlementSellerConfirmed: false,
    settledOrders: [],
  });
  await assertFails(forgedPrintPurchaseBatch.commit());

  const printPurchaseBatch = writeBatch(registeredCustomer);
  printPurchaseBatch.update(doc(registeredCustomer, 'print_products/print-1'), {
    stockQuantity: 4,
    lastOrderId: 'print-order-1',
    updatedAt: new Date(),
  });
  printPurchaseBatch.set(doc(registeredCustomer, 'products/print-order-1'), {
    productType: 'print_order',
    sourcePrintProductId: 'print-1',
    chatId: 'printing_customer-1_not-admin',
    sellerId: 'not-admin',
    buyerId: 'customer-1',
    reservedBy: 'customer-1',
    status: 'Reserved',
    name: 'Test print',
    price: '200',
    category: 'تيشيرتات',
    condition: 'New',
    description: '',
    paymentMethod: 'Cash on Delivery',
    imagePath: '',
    imagePaths: [],
  });
  printPurchaseBatch.set(doc(
    registeredCustomer,
    'chats/printing_customer-1_not-admin',
  ), {
    productId: 'combined_printing_customer-1_not-admin',
    productName: 'حساب مشتريات الطباعة',
    chatType: 'printing',
    buyerId: 'customer-1',
    sellerId: 'not-admin',
    participants: ['customer-1', 'not-admin'],
    offerItems: [{
      source: 'product',
      productId: 'print-order-1',
      itemId: 'print-order-1',
      itemName: 'Test print',
      price: '200',
      imagePaths: [],
      reservedBy: 'customer-1',
      status: 'Reserved',
    }],
    settlementBuyerConfirmed: false,
    settlementSellerConfirmed: false,
    settledOrders: [],
  });
  printPurchaseBatch.set(doc(
    registeredCustomer,
    'products/print-order-1/reservations/customer-1',
  ), {
    productId: 'print-order-1',
    buyerId: 'customer-1',
    sellerId: 'not-admin',
    chatId: 'printing_customer-1_not-admin',
    status: 'Active',
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
  });
  printPurchaseBatch.set(doc(
    registeredCustomer,
    'chats/printing_customer-1_not-admin/orders/product_print-order-1',
  ), {
    orderId: 'product_print-order-1',
    source: 'product',
    productId: 'print-order-1',
    buyerId: 'customer-1',
    sellerId: 'not-admin',
    chatId: 'printing_customer-1_not-admin',
    itemName: 'Test print',
    price: '200',
    imagePaths: [],
    status: 'Reserved',
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
  });
  printPurchaseBatch.set(doc(
    registeredCustomer,
    'products/print-order-1/reservations/customer-1/events/initial-reserve',
  ), {
    type: 'reserved',
    status: 'Active',
    productId: 'print-order-1',
    buyerId: 'customer-1',
    sellerId: 'not-admin',
    actorId: 'customer-1',
    actorRole: 'buyer',
    occurredAt: serverTimestamp(),
  });
  await assertSucceeds(printPurchaseBatch.commit());

  // Printing orders share the same authoritative settlement and immutable
  // sale-record lifecycle as ordinary products.
  const printingSeller = env.authenticatedContext('not-admin', {
    firebase: { sign_in_provider: 'password' },
  }).firestore();
  const printingItem = {
    source: 'product',
    productId: 'print-order-1',
    itemId: 'print-order-1',
    itemName: 'Test print',
    price: '200',
    imagePaths: [],
    reservedBy: 'customer-1',
    status: 'Settled',
    soldTo: 'customer-1',
  };
  const printingSaleRef = doc(
    printingSeller,
    'chats/printing_customer-1_not-admin/sales/product_print-order-1',
  );
  const printingSettlement = writeBatch(printingSeller);
  printingSettlement.update(doc(printingSeller, 'products/print-order-1'), {
    status: 'Sold',
    soldTo: 'customer-1',
    soldAt: serverTimestamp(),
  });
  printingSettlement.update(doc(
    printingSeller,
    'products/print-order-1/reservations/customer-1',
  ), {
    status: 'Settled',
    updatedAt: serverTimestamp(),
  });
  printingSettlement.update(doc(
    printingSeller,
    'chats/printing_customer-1_not-admin/orders/product_print-order-1',
  ), {
    status: 'Settled',
    updatedAt: serverTimestamp(),
  });
  printingSettlement.update(doc(
    printingSeller,
    'chats/printing_customer-1_not-admin',
  ), {
    offerItems: [printingItem],
    settledOrders: [{
      items: [printingItem],
      buyerId: 'customer-1',
      sellerId: 'not-admin',
      chatType: 'printing',
    }],
    settlementBuyerConfirmed: false,
    settlementSellerConfirmed: false,
    updatedAt: serverTimestamp(),
  });
  printingSettlement.set(doc(
    printingSeller,
    'products/print-order-1/reservations/customer-1/events/settle-event',
  ), {
    type: 'settled',
    status: 'Settled',
    productId: 'print-order-1',
    buyerId: 'customer-1',
    sellerId: 'not-admin',
    actorId: 'not-admin',
    actorRole: 'seller',
    occurredAt: serverTimestamp(),
  });
  printingSettlement.set(printingSaleRef, {
    saleId: 'product_print-order-1',
    source: 'product',
    productId: 'print-order-1',
    orderId: 'product_print-order-1',
    buyerId: 'customer-1',
    sellerId: 'not-admin',
    chatId: 'printing_customer-1_not-admin',
    itemName: 'Test print',
    price: '200',
    imagePaths: [],
    status: 'Settled',
    soldAt: serverTimestamp(),
    createdAt: serverTimestamp(),
  });
  await assertSucceeds(printingSettlement.commit());
  await assertFails(updateDoc(printingSaleRef, { status: 'Cancelled' }));
  await assertFails(deleteDoc(printingSaleRef));

  // Group-offer sales also create immutable history tied to the sold source
  // item and its settled buyer reservation in the same atomic write.
  const offerSeller = env.authenticatedContext('not-admin', {
    firebase: { sign_in_provider: 'password' },
  }).firestore();
  const offerSaleRef = doc(
    offerSeller,
    'chats/offers_customer-1_not-admin/sales/offer_sale-offer_sale-item',
  );
  const offerItemRef = doc(offerSeller, 'offers/sale-offer/items/sale-item');
  const offerReservationRef = doc(
    offerSeller,
    'offers/sale-offer/items/sale-item/reservations/customer-1',
  );
  const forgedOfferSale = writeBatch(offerSeller);
  forgedOfferSale.update(offerItemRef, {
    status: 'Sold',
    soldTo: 'customer-1',
    soldAt: serverTimestamp(),
  });
  forgedOfferSale.update(offerReservationRef, {
    status: 'Settled',
    settledAt: serverTimestamp(),
  });
  forgedOfferSale.set(offerSaleRef, {
    saleId: 'offer_sale-offer_sale-item',
    source: 'offer',
    offerId: 'sale-offer',
    itemId: 'sale-item',
    buyerId: 'customer-1',
    sellerId: 'not-admin',
    chatId: 'offers_customer-1_not-admin',
    itemName: 'Sale offer item',
    price: '1',
    imagePaths: [],
    status: 'Settled',
    soldAt: serverTimestamp(),
    createdAt: serverTimestamp(),
  });
  await assertFails(forgedOfferSale.commit());

  const validOfferSale = writeBatch(offerSeller);
  validOfferSale.update(offerItemRef, {
    status: 'Sold',
    soldTo: 'customer-1',
    soldAt: serverTimestamp(),
  });
  validOfferSale.update(offerReservationRef, {
    status: 'Settled',
    settledAt: serverTimestamp(),
  });
  validOfferSale.update(
    doc(offerSeller, 'chats/offers_customer-1_not-admin'),
    {
      offerItems: [{
        source: 'offer',
        offerId: 'sale-offer',
        itemId: 'sale-item',
        itemName: 'Sale offer item',
        price: '350',
        imagePaths: [],
        reservedBy: 'customer-1',
        status: 'Settled',
        soldTo: 'customer-1',
      }],
      updatedAt: serverTimestamp(),
    },
  );
  validOfferSale.set(
    doc(offerSeller, 'chats/offers_customer-1_not-admin/orders/offer_sale-offer_sale-item/events/settle-event'),
    {
      orderId: 'offer_sale-offer_sale-item',
      source: 'offer',
      offerId: 'sale-offer',
      itemId: 'sale-item',
      buyerId: 'customer-1',
      sellerId: 'not-admin',
      chatId: 'offers_customer-1_not-admin',
      type: 'settled',
      status: 'Settled',
      actorId: 'not-admin',
      actorRole: 'seller',
      occurredAt: serverTimestamp(),
    },
  );
  validOfferSale.set(
    doc(offerSeller, 'chats/offers_customer-1_not-admin/orders/offer_sale-offer_sale-item'),
    {
      orderId: 'offer_sale-offer_sale-item',
      source: 'offer',
      offerId: 'sale-offer',
      itemId: 'sale-item',
      buyerId: 'customer-1',
      sellerId: 'not-admin',
      chatId: 'offers_customer-1_not-admin',
      itemName: 'Sale offer item',
      price: '350',
      imagePaths: [],
      status: 'Settled',
      createdAt: serverTimestamp(),
      updatedAt: serverTimestamp(),
    },
  );
  validOfferSale.set(offerSaleRef, {
    saleId: 'offer_sale-offer_sale-item',
    source: 'offer',
    offerId: 'sale-offer',
    itemId: 'sale-item',
    buyerId: 'customer-1',
    sellerId: 'not-admin',
    chatId: 'offers_customer-1_not-admin',
    itemName: 'Sale offer item',
    price: '350',
    imagePaths: [],
    status: 'Settled',
    soldAt: serverTimestamp(),
    createdAt: serverTimestamp(),
  });
  await assertSucceeds(validOfferSale.commit());
  await assertFails(updateDoc(offerSaleRef, { price: '1' }));
  await assertFails(deleteDoc(offerSaleRef));

  const anonymousCustomer = env.authenticatedContext('anonymous-1', {
    firebase: { sign_in_provider: 'anonymous' },
  }).firestore();

  await assertFails(
    setDoc(doc(anonymousCustomer, 'chats/anonymous-created'), {
      buyerId: 'anonymous-1',
      sellerId: 'registered-seller',
      participants: ['anonymous-1', 'registered-seller'],
      chatType: 'ordinary',
      offerItems: [],
    }),
  );
  await assertFails(getDoc(doc(anonymousCustomer, 'chats/anonymous-chat')));
  await assertFails(
    setDoc(doc(anonymousCustomer, 'chats/anonymous-chat/messages/message-1'), {
      senderId: 'anonymous-1',
      text: 'Anonymous message',
      createdAt: new Date(),
    }),
  );

  await assertFails(
    setDoc(doc(anonymousCustomer, 'print_design_requests/anonymous'), {
      ...request,
      customerId: 'anonymous-1',
    }),
  );
  await assertFails(
    setDoc(doc(anonymousCustomer, 'products/anonymous-product'), {
      sellerId: 'anonymous-1',
      name: 'Anonymous listing',
    }),
  );
  await assertFails(
    setDoc(doc(anonymousCustomer, 'offers/anonymous-offer'), {
      sellerId: 'anonymous-1',
      title: 'Anonymous offer',
    }),
  );
  await assertFails(
    updateDoc(doc(anonymousCustomer, 'products/product-1'), {
      status: 'Reserved',
      reservedBy: 'anonymous-1',
    }),
  );
  await assertFails(
    updateDoc(doc(registeredCustomer, 'products/deleted-product'), {
      status: 'Reserved',
      reservedBy: 'customer-1',
      reservedAt: new Date(),
    }),
  );
  await assertFails(
    deleteDoc(doc(anonymousCustomer, 'products/legacy-anonymous-product')),
  );
  await assertFails(
    updateDoc(doc(anonymousCustomer, 'print_products/print-1'), {
      stockQuantity: 4,
    }),
  );
  await assertFails(
    setDoc(doc(anonymousCustomer, 'offers/offer-1/items/item-1/reservations/anonymous-1'), {
      userId: 'anonymous-1',
      status: 'Active',
    }),
  );

  await assertFails(
    setDoc(doc(registeredCustomer, 'print_design_requests/not-admin'), {
      ...request,
      companyId: 'not-admin',
      companyName: 'Regular seller',
    }),
  );

  await assertFails(
    setDoc(doc(registeredCustomer, 'print_design_requests/forged-customer'), {
      ...request,
      customerId: 'someone-else',
    }),
  );

  const forgedChatSeller = env.authenticatedContext('not-admin', {
    firebase: { sign_in_provider: 'password' },
  }).firestore();
  await assertFails(
    updateDoc(doc(forgedChatSeller, 'products/reserved-owner-edit'), {
      price: '1',
    }),
  );
  await assertSucceeds(
    updateDoc(doc(forgedChatSeller, 'products/seller-editable'), {
      price: '300',
    }),
  );
  await assertSucceeds(
    updateDoc(doc(forgedChatSeller, 'products/seller-editable'), {
      status: 'Sold',
      soldTo: null,
      soldAt: serverTimestamp(),
    }),
  );
  await assertSucceeds(
    updateDoc(doc(forgedChatSeller, 'products/reserved-product'), {
      status: 'Available',
      reservedBy: null,
      reservedAt: null,
      updatedAt: serverTimestamp(),
    }),
  );
  await assertFails(
    updateDoc(doc(forgedChatSeller, 'products/other-seller-reserved'), {
      status: 'Available',
      reservedBy: null,
      reservedAt: null,
      updatedAt: serverTimestamp(),
    }),
  );
  await assertSucceeds(
    updateDoc(doc(forgedChatSeller, 'products/seller-editable'), {
      status: 'Available',
      reservedBy: null,
      reservedAt: null,
      soldTo: null,
      soldAt: null,
    }),
  );
  await assertSucceeds(
    updateDoc(doc(forgedChatSeller, 'products/reserved-owner-edit'), {
      status: 'Sold',
      soldTo: 'customer-1',
      soldAt: serverTimestamp(),
    }),
  );
  await assertFails(
    updateDoc(doc(forgedChatSeller, 'products/other-seller-reserved'), {
      status: 'Sold',
      soldTo: 'customer-1',
      soldAt: new Date(),
    }),
  );
  await assertFails(
    updateDoc(doc(forgedChatSeller, 'offers/other-seller-offer/items/item-1'), {
      status: 'Sold',
      soldTo: 'customer-1',
      soldAt: new Date(),
    }),
  );

  const regularSeller = env.authenticatedContext('not-admin', {
    firebase: { sign_in_provider: 'password' },
  }).firestore();
  await assertFails(
    setDoc(doc(regularSeller, 'print_businesses/not-admin'), {
      ownerId: 'not-admin',
      name: 'Fake official catalog',
      active: true,
      officialCatalog: true,
    }),
  );
  await assertFails(
    updateDoc(doc(regularSeller, 'print_businesses/not-admin'), {
      officialCatalog: true,
    }),
  );
  await assertSucceeds(
    updateDoc(doc(regularSeller, 'products/product-1'), {
      isDeleted: true,
      cleanupPending: true,
      deletedAt: new Date(),
      updatedAt: new Date(),
    }),
  );
  await assertFails(
    updateDoc(doc(regularSeller, 'products/reserved-delete-product'), {
      isDeleted: true,
      cleanupPending: true,
      deletedAt: new Date(),
      updatedAt: new Date(),
    }),
  );

  const admin = env.authenticatedContext('admin-1', {
    firebase: { sign_in_provider: 'password' },
  }).firestore();
  await assertSucceeds(
    updateDoc(doc(admin, 'print_businesses/admin-1'), {
      officialCatalog: true,
    }),
  );

  console.log('Firestore rules tests passed: design requests, admin-only catalog marker, and ownership checks.');
} finally {
  await env.cleanup();
}
