import 'company_firebase.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import 'interests.dart';
import 'offer_model.dart';
import 'chat_service.dart';
import 'cloudinary_service.dart';

class OfferService {
  final FirebaseFirestore _firestore = CompanyFirebase.firestore;

  final FirebaseAuth _auth = FirebaseAuth.instance;

  CollectionReference<Map<String, dynamic>> get _offers {
    return CompanyFirebase.collection('offers');
  }

  String get _uid {
    final user = _auth.currentUser;

    if (user == null) {
      throw StateError('User must be signed in.');
    }

    return user.uid;
  }

  String get _registeredUid {
    final user = _auth.currentUser;
    if (user == null) {
      throw StateError('User must be signed in.');
    }
    if (user.isAnonymous) {
      throw StateError('يجب تسجيل حساب مسجل قبل إنشاء العروض أو إضافة قطع إليها.');
    }
    return user.uid;
  }

  Future<String> createOffer(Offer offer) async {
    final uid = _registeredUid;

    final offerData = offer.toFirestore();
    offerData['sellerId'] = uid;

    final reference = await _offers.add(offerData);

    return reference.id;
  }

  Future<String> addOfferItem({
    required String offerId,
    required OfferItem item,
  }) async {
    final uid = _registeredUid;

    if (offerId.isEmpty) {
      throw ArgumentError('Offer ID is required.');
    }

    final offerReference = _offers.doc(offerId);
    final offerSnapshot = await offerReference.get();

    if (!offerSnapshot.exists) {
      throw StateError('Offer not found.');
    }

    final offerData = offerSnapshot.data() ?? {};

    if (offerData['sellerId'] != uid) {
      throw StateError('You can only add items to your own offers.');
    }
    if (offerData['isDeleted'] == true) {
      throw StateError('A deleted offer cannot receive new items.');
    }

    final itemReference = offerReference.collection('items').doc();

    await itemReference.set(item.toFirestore());

    return itemReference.id;
  }

  Future<bool> deleteOffer(String offerId) async {
    final uid = _uid;
    if (offerId.isEmpty) {
      throw ArgumentError('Offer ID is required.');
    }

    final offerReference = _offers.doc(offerId);
    final offerSnapshot = await offerReference.get();
    if (!offerSnapshot.exists) return true;

    final offerData = offerSnapshot.data() ?? {};
    if (offerData['sellerId'] != uid) {
      throw StateError('You can only delete your own offers.');
    }

    // Hide the offer first so no new reservation can race with cleanup.
    if (offerData['isDeleted'] != true) {
      await offerReference.update({
        'isDeleted': true,
        'deletedAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }

    final itemsSnapshot =
        await offerReference.collection('items').get();
    // Sold items are copied into settledOrders in buyer/seller chats.
    // Keep their Cloudinary images so historical sales remain viewable after
    // the parent offer is removed.
    final itemAssets = itemsSnapshot.docs
        .where((document) {
          final status = document.data()['status'];
          return status != 'Sold' && status != 'Settled';
        })
        .map((document) {
      final data = document.data();
      final rawImages = data['imagePaths'];
      final urls = rawImages is List
          ? rawImages.whereType<String>().toList()
          : <String>[];
      final legacyImage = data['imagePath'] as String?;
      if (legacyImage != null && legacyImage.isNotEmpty) {
        urls.add(legacyImage);
      }
      return <String, dynamic>{
        'itemId': document.id,
        'assetUrls': urls,
      };
    }).toList();

    // Cloudinary is called through the authenticated Worker. Chat media URLs
    // are never included here, so message attachments remain untouched.
    try {
      for (var offset = 0; offset < itemAssets.length; offset += 25) {
        final end = (offset + 25 < itemAssets.length)
            ? offset + 25
            : itemAssets.length;
        await CloudinaryService().deleteOfferAssets(
          offerId: offerId,
          items: itemAssets.sublist(offset, end),
        );
      }
    } catch (error, stackTrace) {
      // The offer is already hidden from the marketplace. Keep its source
      // documents so cleanup can safely retry on the next app launch.
      debugPrint('T_SHIRT_ART OFFER IMAGE CLEANUP PENDING: $error');
      debugPrintStack(stackTrace: stackTrace);
      return false;
    }

    // Keep conversation messages and completed sales, but remove deleted
    // offer items from the active combined-order view.
    final chats = await CompanyFirebase.collection('chats')
        .where('participants', arrayContains: uid)
        .get();
    for (var offset = 0; offset < chats.docs.length; offset += 450) {
      final batch = _firestore.batch();
      var hasWrites = false;
      final end = (offset + 450 < chats.docs.length)
          ? offset + 450
          : chats.docs.length;
      for (final chatDocument in chats.docs.sublist(offset, end)) {
        final chatData = chatDocument.data();
        final participants = chatData['participants'];
        if (chatData['sellerId'] != uid ||
            participants is! List ||
            !participants.contains(uid)) {
          continue;
        }
        final rawItems = chatData['offerItems'];
        if (rawItems is! List) {
          continue;
        }

        var changed = false;
        final updatedItems = rawItems.whereType<Map>().map((rawItem) {
          final item = Map<String, dynamic>.from(rawItem);
          if (item['offerId'] == offerId &&
              item['status'] != 'Settled' &&
              item['status'] != 'Cancelled') {
            item['status'] = 'Cancelled';
            changed = true;
          }
          return item;
        }).toList();

        if (changed) {
          hasWrites = true;
          batch.update(chatDocument.reference, {
            'offerItems': updatedItems,
            'updatedAt': FieldValue.serverTimestamp(),
          });
        }
      }
      if (hasWrites) {
        await batch.commit();
      }
    }

    // Firestore does not cascade-delete subcollections. Explicitly remove
    // reservations and item documents after the parent is marked deleted.
    final documentsToDelete =
        <DocumentReference<Map<String, dynamic>>>[];
    for (final itemDocument in itemsSnapshot.docs) {
      final reservations = await itemDocument.reference
          .collection('reservations')
          .get();
      documentsToDelete.addAll(
        reservations.docs.map((document) => document.reference),
      );
      documentsToDelete.add(itemDocument.reference);
    }

    for (var offset = 0; offset < documentsToDelete.length; offset += 450) {
      final batch = _firestore.batch();
      final end = (offset + 450 < documentsToDelete.length)
          ? offset + 450
          : documentsToDelete.length;
      for (final reference in documentsToDelete.sublist(offset, end)) {
        batch.delete(reference);
      }
      await batch.commit();
    }

    await offerReference.delete();
    return true;
  }

  /// Finishes cleanup for offers that older app versions only soft-deleted.
  /// Failed cleanup remains retryable on the next app launch.
  Future<void> cleanupPreviouslyDeletedOffers() async {
    final uid = _uid;
    final snapshot = await _offers
        .where('sellerId', isEqualTo: uid)
        .get();

    for (final document in snapshot.docs) {
      if (document.data()['isDeleted'] != true) continue;
      try {
        await deleteOffer(document.id);
      } catch (error, stackTrace) {
        debugPrint('T_SHIRT_ART DELETED OFFER CLEANUP ERROR: $error');
        debugPrintStack(stackTrace: stackTrace);
      }
    }
  }

  Stream<List<Offer>> watchOffers() {
    return _offers
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .where((document) => document.data()['isDeleted'] != true)
              .map(Offer.fromFirestore)
              .toList(),
        );
  }

  Stream<List<Offer>> watchRecommendedOffers(List<String> interests) {
    final normalizedInterests = interests
        .map((interest) => interest.trim())
        .where((interest) => interest.isNotEmpty)
        .toList();

    if (normalizedInterests.isEmpty) {
      return Stream.value(const <Offer>[]);
    }

    return watchOffers().asyncMap((offers) async {
      final recommended = <Offer>[];

      for (final offer in offers) {
        if (offer.id == null || offer.id!.isEmpty) {
          continue;
        }

        final items = await watchOfferItems(offer.id!).first;

        final hasMatch = items.any((item) {
          return normalizedInterests.any((interest) {
            return TShirtArtInterests.matchesInterest(
              interest: interest,
              category: item.category,
            );
          });
        });

        if (hasMatch) {
          recommended.add(offer);
        }
      }

      return recommended;
    });
  }

  Stream<Offer?> watchOffer(String offerId) {
    if (offerId.isEmpty) {
      return Stream.value(null);
    }

    return _offers
        .doc(offerId)
        .snapshots()
        .map(
          (snapshot) => snapshot.exists ? Offer.fromFirestore(snapshot) : null,
        );
  }

  Stream<List<OfferItem>> watchOfferItems(String offerId) {
    if (offerId.isEmpty) {
      return Stream.value(const <OfferItem>[]);
    }

    return _offers
        .doc(offerId)
        .collection('items')
        .snapshots()
        .map((snapshot) => snapshot.docs.map(OfferItem.fromFirestore).toList());
  }

  Map<String, dynamic> _buildOfferChatProjection({
    required DocumentSnapshot<Map<String, dynamic>> chatSnapshot,
    required String chatId,
    required String buyerId,
    required String sellerId,
    required String offerId,
    required String itemId,
    required Map<String, dynamic> itemData,
  }) {
    final itemName = itemData['name']?.toString() ?? 'قطعة من العرض';
    final price = itemData['price']?.toString() ?? '0';
    final imagesRaw = itemData['imagePaths'];
    final images = imagesRaw is List
        ? imagesRaw.whereType<String>().toList()
        : <String>[];
    final newItem = <String, dynamic>{
      'source': 'offer',
      'offerId': offerId,
      'itemId': itemId,
      'itemName': itemName,
      'price': price,
      'imagePaths': images,
      'reservedBy': buyerId,
      'status': 'Reserved',
    };

    if (!chatSnapshot.exists) {
      return {
        'productId': 'combined_$chatId',
        'productName': 'حساب مشتريات العروض',
        'chatType': 'offers',
        'buyerId': buyerId,
        'sellerId': sellerId,
        'participants': [buyerId, sellerId],
        'offerItems': [newItem],
        'settlementBuyerConfirmed': false,
        'settlementSellerConfirmed': false,
        'settledOrders': <Map<String, dynamic>>[],
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
        'lastMessage': 'تم حجز $itemName',
      };
    }

    final data = chatSnapshot.data() ?? {};
    final participants = data['participants'];
    if ((data['chatType'] != null && data['chatType'] != 'offers') ||
        data['buyerId'] != buyerId ||
        data['sellerId'] != sellerId ||
        participants is! List ||
        !participants.contains(buyerId) ||
        !participants.contains(sellerId)) {
      throw StateError('Offer chat participants do not match the reservation.');
    }

    final rawItems = data['offerItems'];
    final items = rawItems is List
        ? rawItems.whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item)).toList()
        : <Map<String, dynamic>>[];
    final history = data['settledOrders'];
    final wasSettled = history is List && history.whereType<Map>().any((order) {
      final orderItems = order['items'];
      return orderItems is List && orderItems.whereType<Map>().any(
        (settledItem) =>
            settledItem['offerId'] == offerId &&
            settledItem['itemId'] == itemId,
      );
    });
    if (wasSettled) {
      throw StateError('A completed offer item cannot be reserved again.');
    }

    final index = items.indexWhere((item) =>
        item['source'] == 'offer' &&
        item['offerId'] == offerId &&
        item['itemId'] == itemId);
    if (index >= 0) {
      if (items[index]['status'] != 'Cancelled') {
        throw StateError('The offer item already exists as an active chat order.');
      }
      items[index] = newItem;
    } else {
      items.add(newItem);
    }

    return {
      'offerItems': items,
      'settlementBuyerConfirmed': false,
      'settlementSellerConfirmed': false,
      'updatedAt': FieldValue.serverTimestamp(),
      'lastMessage': 'تم حجز $itemName',
    };
  }

  Map<String, dynamic> _buildOfferOrderProjection({
    required DocumentSnapshot<Map<String, dynamic>> orderSnapshot,
    required String orderId,
    required String offerId,
    required String itemId,
    required String chatId,
    required String buyerId,
    required String sellerId,
    required Map<String, dynamic> itemData,
  }) {
    final itemName = itemData['name']?.toString() ?? 'قطعة من العرض';
    final price = itemData['price']?.toString() ?? '0';
    final imagesRaw = itemData['imagePaths'];
    final images = imagesRaw is List
        ? imagesRaw.whereType<String>().toList()
        : <String>[];

    if (orderSnapshot.exists) {
      final existing = orderSnapshot.data() ?? {};
      if (existing['source'] != 'offer' ||
          existing['offerId'] != offerId ||
          existing['itemId'] != itemId ||
          existing['chatId'] != chatId ||
          existing['buyerId'] != buyerId ||
          existing['sellerId'] != sellerId ||
          existing['status'] != 'Cancelled') {
        throw StateError('An existing offer order cannot be replaced.');
      }
    }

    return {
      'orderId': orderId,
      'source': 'offer',
      'offerId': offerId,
      'itemId': itemId,
      'buyerId': buyerId,
      'sellerId': sellerId,
      'chatId': chatId,
      'itemName': itemName,
      'price': price,
      'imagePaths': images,
      'status': 'Reserved',
      if (!orderSnapshot.exists) 'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    };
  }

  Future<void> reserveItem({
    required String offerId,
    required String itemId,
  }) async {
    final uid = _registeredUid;

    if (offerId.isEmpty || itemId.isEmpty) {
      throw ArgumentError('Offer ID and item ID are required.');
    }

    final itemReference = _offers.doc(offerId).collection('items').doc(itemId);

    final reservationReference = itemReference
        .collection('reservations')
        .doc(uid);
    final eventCollection = reservationReference.collection('events');
    final waitingEventRef = eventCollection.doc();
    final reservedEventRef = eventCollection.doc();
    String? notificationSellerId;
    var notificationItemName = 'قطعة من العرض';

    await _firestore.runTransaction((transaction) async {
      final offerSnapshot = await transaction.get(_offers.doc(offerId));
      if (!offerSnapshot.exists || offerSnapshot.data()?['isDeleted'] == true) {
        throw StateError('This offer is no longer available.');
      }

      final itemSnapshot = await transaction.get(itemReference);
      final reservationSnapshot = await transaction.get(reservationReference);

      if (!itemSnapshot.exists) {
        throw StateError('Offer item not found.');
      }

      final itemData = itemSnapshot.data() ?? {};
      final reservationData = reservationSnapshot.data() ?? {};

      final currentStatus = itemData['status'] as String? ?? 'Available';
      final currentReservedBy = itemData['reservedBy'] as String?;

      if (currentReservedBy == uid || reservationData['status'] == 'Active') {
        throw StateError('You already have an active reservation.');
      }

      if (reservationData['status'] == 'Waiting') {
        throw StateError('You are already in the waiting list.');
      }

      final rawWaitingUsers = itemData['waitingUsers'];

      final waitingUsers = rawWaitingUsers is List
          ? rawWaitingUsers.whereType<String>().toList()
          : <String>[];

      if (currentStatus == 'Sold') {
        throw StateError('This item has already been sold.');
      }

      // The first waiting buyer must claim an available item before
      // anyone else can reserve it.
      if (currentStatus == 'Available' &&
          (currentReservedBy == null || currentReservedBy.isEmpty) &&
          waitingUsers.isNotEmpty) {
        throw StateError('Other buyers have priority in the waiting list.');
      }

      if (currentStatus != 'Available' ||
          (currentReservedBy != null && currentReservedBy.isNotEmpty)) {
        if (waitingUsers.contains(uid)) {
          throw StateError('You are already in the waiting list.');
        }

        transaction.set(reservationReference, {
          'userId': uid,
          'offerId': offerId,
          'itemId': itemId,
          'status': 'Waiting',
          'createdAt': FieldValue.serverTimestamp(),
          'cancelledAt': null,
        });

        transaction.update(itemReference, {
          'waitingUsers': [...waitingUsers, uid],
        });
        transaction.set(waitingEventRef, {
          'type': 'waitlisted', 'status': 'Waiting',
          'offerId': offerId, 'itemId': itemId,
          'userId': uid, 'actorId': uid,
          'occurredAt': FieldValue.serverTimestamp(),
        });

        return;
      }

      final sellerId = offerSnapshot.data()?['sellerId'] as String? ?? '';
      if (sellerId.isEmpty || sellerId == uid) {
        throw StateError('Invalid offer seller.');
      }
      notificationSellerId = sellerId;
      notificationItemName = itemData['name']?.toString() ?? notificationItemName;
      final chatId = 'offers_${uid}_${sellerId}';
      final chatReference = CompanyFirebase.collection('chats').doc(chatId);
      final chatSnapshot = await transaction.get(chatReference);
      final orderId = 'offer_${offerId}_${itemId}';
      final orderReference = chatReference.collection('orders').doc(orderId);
      final orderSnapshot = await transaction.get(orderReference);
      final orderEventReference = orderReference.collection('events').doc();
      final chatProjection = _buildOfferChatProjection(
        chatSnapshot: chatSnapshot,
        chatId: chatId,
        buyerId: uid,
        sellerId: sellerId,
        offerId: offerId,
        itemId: itemId,
        itemData: itemData,
      );
      final orderProjection = _buildOfferOrderProjection(
        orderSnapshot: orderSnapshot,
        orderId: orderId,
        offerId: offerId,
        itemId: itemId,
        chatId: chatId,
        buyerId: uid,
        sellerId: sellerId,
        itemData: itemData,
      );

      transaction.set(reservationReference, {
        'userId': uid,
        'offerId': offerId,
        'itemId': itemId,
        'status': 'Active',
        'createdAt': FieldValue.serverTimestamp(),
        'cancelledAt': null,
      });

      transaction.update(itemReference, {
        'status': 'Reserved',
        'reservedBy': uid,
        'reservedAt': FieldValue.serverTimestamp(),
        'waitingUsers': waitingUsers,
      });
      transaction.set(reservedEventRef, {
        'type': 'reserved', 'status': 'Active',
        'offerId': offerId, 'itemId': itemId,
        'userId': uid, 'actorId': uid,
        'occurredAt': FieldValue.serverTimestamp(),
      });
      if (chatSnapshot.exists) {
        transaction.update(chatReference, chatProjection);
      } else {
        transaction.set(chatReference, chatProjection);
      }
      transaction.set(
        orderReference,
        orderProjection,
        SetOptions(merge: true),
      );
      transaction.set(orderEventReference, {
        'type': orderSnapshot.exists ? 'rebooked' : 'reserved',
        'orderId': orderId,
        'source': 'offer',
        'offerId': offerId,
        'itemId': itemId,
        'buyerId': uid,
        'sellerId': sellerId,
        'chatId': chatId,
        'status': 'Reserved',
        'actorId': uid,
        'actorRole': 'buyer',
        'occurredAt': FieldValue.serverTimestamp(),
      });
    });

    if (notificationSellerId != null) {
      await ChatService().notifyOfferReservation(
        sellerId: notificationSellerId!,
        offerId: offerId,
        itemName: notificationItemName,
        chatId: 'offers_${uid}_${notificationSellerId}',
      );
    }
  }

  Future<void> claimWaitingReservation({
    required String offerId,
    required String itemId,
  }) async {
    // Hidden offers block both new reservations and waitlist claims.
    final uid = _registeredUid;

    if (offerId.isEmpty || itemId.isEmpty) {
      throw ArgumentError('Offer ID and item ID are required.');
    }

    final itemReference = _offers.doc(offerId).collection('items').doc(itemId);

    final reservationReference = itemReference
        .collection('reservations')
        .doc(uid);
    final eventRef = reservationReference.collection('events').doc();
    String? notificationSellerId;
    var notificationItemName = 'قطعة من العرض';

    await _firestore.runTransaction((transaction) async {
      final offerSnapshot = await transaction.get(_offers.doc(offerId));
      if (!offerSnapshot.exists || offerSnapshot.data()?['isDeleted'] == true) {
        throw StateError('This offer is no longer available.');
      }

      final itemSnapshot = await transaction.get(itemReference);
      final reservationSnapshot = await transaction.get(reservationReference);

      if (!itemSnapshot.exists) {
        throw StateError('Offer item not found.');
      }

      if (!reservationSnapshot.exists) {
        throw StateError('Waiting reservation not found.');
      }

      final itemData = itemSnapshot.data() ?? {};

      final reservationData = reservationSnapshot.data() ?? {};

      final rawWaitingUsers = itemData['waitingUsers'];

      final waitingUsers = rawWaitingUsers is List
          ? rawWaitingUsers.whereType<String>().toList()
          : <String>[];

      final currentStatus = itemData['status'] as String? ?? 'Available';

      final currentReservedBy = itemData['reservedBy'] as String?;

      if (reservationData['status'] != 'Waiting') {
        throw StateError('Reservation is not waiting.');
      }

      if (currentStatus != 'Available' ||
          (currentReservedBy != null && currentReservedBy.isNotEmpty)) {
        throw StateError('This item is not available yet.');
      }

      if (waitingUsers.isEmpty || waitingUsers.first != uid) {
        throw StateError('You are not first in the waiting list.');
      }

      final sellerId = offerSnapshot.data()?['sellerId'] as String? ?? '';
      if (sellerId.isEmpty || sellerId == uid) {
        throw StateError('Invalid offer seller.');
      }
      notificationSellerId = sellerId;
      notificationItemName = itemData['name']?.toString() ?? notificationItemName;
      final chatId = 'offers_${uid}_${sellerId}';
      final chatReference = CompanyFirebase.collection('chats').doc(chatId);
      final chatSnapshot = await transaction.get(chatReference);
      final orderId = 'offer_${offerId}_${itemId}';
      final orderReference = chatReference.collection('orders').doc(orderId);
      final orderSnapshot = await transaction.get(orderReference);
      final orderEventReference = orderReference.collection('events').doc();
      final chatProjection = _buildOfferChatProjection(
        chatSnapshot: chatSnapshot,
        chatId: chatId,
        buyerId: uid,
        sellerId: sellerId,
        offerId: offerId,
        itemId: itemId,
        itemData: itemData,
      );
      final orderProjection = _buildOfferOrderProjection(
        orderSnapshot: orderSnapshot,
        orderId: orderId,
        offerId: offerId,
        itemId: itemId,
        chatId: chatId,
        buyerId: uid,
        sellerId: sellerId,
        itemData: itemData,
      );

      transaction.update(reservationReference, {
        'status': 'Active',
        'cancelledAt': null,
      });

      transaction.update(itemReference, {
        'status': 'Reserved',
        'reservedBy': uid,
        'reservedAt': FieldValue.serverTimestamp(),
        'waitingUsers': waitingUsers.sublist(1),
      });
      transaction.set(eventRef, {
        'type': 'claimed', 'status': 'Active',
        'offerId': offerId, 'itemId': itemId,
        'userId': uid, 'actorId': uid,
        'occurredAt': FieldValue.serverTimestamp(),
      });
      if (chatSnapshot.exists) {
        transaction.update(chatReference, chatProjection);
      } else {
        transaction.set(chatReference, chatProjection);
      }
      transaction.set(
        orderReference,
        orderProjection,
        SetOptions(merge: true),
      );
      transaction.set(orderEventReference, {
        'type': 'claimed',
        'orderId': orderId,
        'source': 'offer',
        'offerId': offerId,
        'itemId': itemId,
        'buyerId': uid,
        'sellerId': sellerId,
        'chatId': chatId,
        'status': 'Reserved',
        'actorId': uid,
        'actorRole': 'buyer',
        'occurredAt': FieldValue.serverTimestamp(),
      });
    });

    if (notificationSellerId != null) {
      await ChatService().notifyOfferReservation(
        sellerId: notificationSellerId!,
        offerId: offerId,
        itemName: notificationItemName,
        chatId: 'offers_${uid}_${notificationSellerId}',
      );
    }
  }

  Stream<List<Map<String, dynamic>>> watchItemReservations({
    required String offerId,
    required String itemId,
  }) {
    return _offers
        .doc(offerId)
        .collection('items')
        .doc(itemId)
        .collection('reservations')
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map((doc) => {'id': doc.id, ...doc.data()})
              .toList(),
        );
  }

  Stream<Map<String, dynamic>?> watchReservation({
    required String offerId,
    required String itemId,
    required String userId,
  }) {
    return _offers
        .doc(offerId)
        .collection('items')
        .doc(itemId)
        .collection('reservations')
        .doc(userId)
        .snapshots()
        .map((snapshot) => snapshot.exists ? snapshot.data() : null);
  }

  Future<void> cancelReservation({
    required String offerId,
    required String itemId,
  }) async {
    final uid = _registeredUid;
    if (offerId.isEmpty || itemId.isEmpty) {
      throw ArgumentError('Offer ID and item ID are required.');
    }

    final offerReference = _offers.doc(offerId);
    final itemReference = offerReference.collection('items').doc(itemId);
    final reservationReference =
        itemReference.collection('reservations').doc(uid);
    final eventReference =
        reservationReference.collection('events').doc();

    await _firestore.runTransaction<void>((transaction) async {
      // Read every source and projection document before performing writes.
      final offerSnapshot = await transaction.get(offerReference);
      final itemSnapshot = await transaction.get(itemReference);
      final reservationSnapshot = await transaction.get(reservationReference);

      if (!offerSnapshot.exists || !itemSnapshot.exists) {
        throw StateError('Offer item not found.');
      }
      if (!reservationSnapshot.exists) {
        throw StateError('Reservation not found.');
      }

      final offerData = offerSnapshot.data() ?? {};
      final itemData = itemSnapshot.data() ?? {};
      final reservationData = reservationSnapshot.data() ?? {};
      final sellerId = offerData['sellerId'] as String? ?? '';
      if (sellerId.isEmpty || sellerId == uid) {
        throw StateError('Invalid offer seller.');
      }
      if (itemData['status'] == 'Sold' ||
          reservationData['status'] == 'Settled') {
        throw StateError('A sold item cannot be cancelled.');
      }

      final rawWaitingUsers = itemData['waitingUsers'];
      final waitingUsers = rawWaitingUsers is List
          ? rawWaitingUsers.whereType<String>().toList()
          : <String>[];

      final isWaiting = reservationData['status'] == 'Waiting';
      if (isWaiting) {
        final itemStatus = itemData['status'];
        final reservedBy = itemData['reservedBy'] as String?;
        final validWaitingItem =
            (itemStatus == 'Reserved' &&
                reservedBy != null &&
                reservedBy != uid) ||
            (itemStatus == 'Available' &&
                (reservedBy == null || reservedBy.isEmpty));
        if (!validWaitingItem || !waitingUsers.contains(uid)) {
          throw StateError('Waiting-list entry is no longer active.');
        }

        transaction.update(reservationReference, {
          'status': 'Cancelled',
          'cancelledAt': FieldValue.serverTimestamp(),
        });
        transaction.update(itemReference, {
          'waitingUsers': waitingUsers.where((id) => id != uid).toList(),
        });
        transaction.set(eventReference, {
          'type': 'waitlist_cancelled',
          'status': 'Cancelled',
          'offerId': offerId,
          'itemId': itemId,
          'userId': uid,
          'actorId': uid,
          'occurredAt': FieldValue.serverTimestamp(),
        });
        return;
      }

      if (reservationData['status'] != 'Active' ||
          itemData['status'] != 'Reserved' ||
          itemData['reservedBy'] != uid) {
        throw StateError('Reservation is no longer active.');
      }

      // Active offer reservations have a directional buyer/seller chat.
      // Keep its compatibility projection in the same transaction as the
      // authoritative offer item and reservation transition.
      final chatId = 'offers_${uid}_${sellerId}';
      final chatReference = CompanyFirebase.collection('chats').doc(chatId);
      final chatSnapshot = await transaction.get(chatReference);
      final orderId = 'offer_${offerId}_${itemId}';
      final orderReference = chatReference.collection('orders').doc(orderId);
      final orderSnapshot = await transaction.get(orderReference);
      final orderEventReference = orderReference.collection('events').doc();
      List<Map<String, dynamic>>? updatedChatItems;

      if (!chatSnapshot.exists) {
        throw StateError('The active offer purchase chat is missing.');
      }
      if (chatSnapshot.exists) {
        final chatData = chatSnapshot.data() ?? {};
        final participants = chatData['participants'];
        if (chatData['chatType'] != 'offers' ||
            chatData['buyerId'] != uid ||
            chatData['sellerId'] != sellerId ||
            participants is! List ||
            !participants.contains(uid) ||
            !participants.contains(sellerId)) {
          throw StateError('Offer chat participants do not match the reservation.');
        }

        final rawItems = chatData['offerItems'];
        final chatItems = rawItems is List
            ? rawItems.whereType<Map>()
                .map((item) => Map<String, dynamic>.from(item)).toList()
            : <Map<String, dynamic>>[];
        final matchingIndex = chatItems.indexWhere((item) =>
            item['source'] == 'offer' &&
            item['offerId'] == offerId &&
            item['itemId'] == itemId &&
            item['reservedBy'] == uid &&
            item['status'] == 'Reserved');
        if (matchingIndex < 0) {
          throw StateError('The active offer is missing from its purchase chat.');
        }
        if (orderSnapshot.exists) {
          final orderData = orderSnapshot.data() ?? {};
          if (orderData['source'] != 'offer' ||
              orderData['offerId'] != offerId ||
              orderData['itemId'] != itemId ||
              orderData['buyerId'] != uid ||
              orderData['sellerId'] != sellerId ||
              orderData['chatId'] != chatId ||
              orderData['status'] != 'Reserved') {
            throw StateError('The normalized offer order is inconsistent.');
          }
        }
        chatItems[matchingIndex]['status'] = 'Cancelled';
        updatedChatItems = chatItems;
      }

      transaction.update(reservationReference, {
        'status': 'Cancelled',
        'cancelledAt': FieldValue.serverTimestamp(),
      });
      transaction.update(itemReference, {
        'status': 'Available',
        'reservedBy': null,
        'reservedAt': null,
        'waitingUsers': waitingUsers,
      });
      transaction.set(eventReference, {
        'type': 'cancelled',
        'status': 'Cancelled',
        'offerId': offerId,
        'itemId': itemId,
        'userId': uid,
        'actorId': uid,
        'occurredAt': FieldValue.serverTimestamp(),
      });
      final orderUpdate = <String, dynamic>{
        'status': 'Cancelled',
        'updatedAt': FieldValue.serverTimestamp(),
      };
      if (orderSnapshot.exists) {
        transaction.update(orderReference, orderUpdate);
      } else {
        final imagesRaw = itemData['imagePaths'];
        transaction.set(orderReference, {
          'orderId': orderId,
          'source': 'offer',
          'offerId': offerId,
          'itemId': itemId,
          'buyerId': uid,
          'sellerId': sellerId,
          'chatId': chatId,
          'itemName': itemData['name']?.toString() ?? '',
          'price': itemData['price']?.toString() ?? '0',
          'imagePaths': imagesRaw is List
              ? imagesRaw.whereType<String>().toList()
              : <String>[],
          'status': 'Cancelled',
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
      transaction.set(orderEventReference, {
        'type': 'cancelled',
        'orderId': orderId,
        'source': 'offer',
        'offerId': offerId,
        'itemId': itemId,
        'buyerId': uid,
        'sellerId': sellerId,
        'chatId': chatId,
        'status': 'Cancelled',
        'actorId': uid,
        'actorRole': 'buyer',
        'occurredAt': FieldValue.serverTimestamp(),
      });
      if (updatedChatItems != null) {
        transaction.update(chatReference, {
          'offerItems': updatedChatItems,
          'settlementBuyerConfirmed': false,
          'settlementSellerConfirmed': false,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
    });
  }

  /// Allows the offer owner to cancel an active buyer reservation.
  /// Source item, buyer reservation, chat projection, normalized order, and
  /// immutable lifecycle events are committed together.
  Future<void> cancelReservationBySeller({
    required String offerId,
    required String itemId,
  }) async {
    final sellerId = _registeredUid;
    if (offerId.isEmpty || itemId.isEmpty) {
      throw ArgumentError('Offer ID and item ID are required.');
    }

    final offerRef = _offers.doc(offerId);
    final itemRef = offerRef.collection('items').doc(itemId);
    String? buyerId;
    String? itemName;

    await _firestore.runTransaction<void>((transaction) async {
      final offerSnapshot = await transaction.get(offerRef);
      final itemSnapshot = await transaction.get(itemRef);
      if (!offerSnapshot.exists || !itemSnapshot.exists) {
        throw StateError('Offer item not found.');
      }
      final offerData = offerSnapshot.data() ?? {};
      final itemData = itemSnapshot.data() ?? {};
      if (offerData['sellerId'] != sellerId) {
        throw StateError('Only the offer owner can cancel this reservation.');
      }
      if (itemData['status'] != 'Reserved' ||
          itemData['reservedBy'] is! String ||
          (itemData['reservedBy'] as String).isEmpty) {
        throw StateError('There is no active reservation to cancel.');
      }

      final reservedBuyerId = itemData['reservedBy'] as String;
      final reservationRef =
          itemRef.collection('reservations').doc(reservedBuyerId);
      final reservationSnapshot = await transaction.get(reservationRef);
      if (!reservationSnapshot.exists ||
          reservationSnapshot.data()?['status'] != 'Active' ||
          reservationSnapshot.data()?['userId'] != reservedBuyerId) {
        throw StateError('The buyer reservation is inconsistent.');
      }

      final chatId = 'offers_${reservedBuyerId}_${sellerId}';
      final chatRef = CompanyFirebase.collection('chats').doc(chatId);
      final orderId = 'offer_${offerId}_${itemId}';
      final orderRef = chatRef.collection('orders').doc(orderId);
      final chatSnapshot = await transaction.get(chatRef);
      final orderSnapshot = await transaction.get(orderRef);
      if (!chatSnapshot.exists || !orderSnapshot.exists) {
        throw StateError('The offer purchase chat or normalized order is missing.');
      }

      final chatData = chatSnapshot.data() ?? {};
      final participants = chatData['participants'];
      if (chatData['chatType'] != 'offers' ||
          chatData['buyerId'] != reservedBuyerId ||
          chatData['sellerId'] != sellerId ||
          participants is! List ||
          !participants.contains(reservedBuyerId) ||
          !participants.contains(sellerId)) {
        throw StateError('Offer chat participants do not match the reservation.');
      }
      final orderData = orderSnapshot.data() ?? {};
      if (orderData['orderId'] != orderId ||
          orderData['source'] != 'offer' ||
          orderData['offerId'] != offerId ||
          orderData['itemId'] != itemId ||
          orderData['buyerId'] != reservedBuyerId ||
          orderData['sellerId'] != sellerId ||
          orderData['chatId'] != chatId ||
          orderData['status'] != 'Reserved') {
        throw StateError('The normalized offer order is inconsistent.');
      }

      final rawItems = chatData['offerItems'];
      final chatItems = rawItems is List
          ? rawItems.whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item)).toList()
          : <Map<String, dynamic>>[];
      final itemIndex = chatItems.indexWhere((item) =>
          item['source'] == 'offer' &&
          item['offerId'] == offerId &&
          item['itemId'] == itemId &&
          item['reservedBy'] == reservedBuyerId &&
          item['status'] == 'Reserved');
      if (itemIndex < 0) {
        throw StateError('The active offer is missing from its purchase chat.');
      }
      chatItems[itemIndex]['status'] = 'Cancelled';

      final reservationEventRef = reservationRef.collection('events').doc();
      final orderEventRef = orderRef.collection('events').doc();
      final now = FieldValue.serverTimestamp();

      transaction.update(itemRef, {
        'status': 'Available',
        'reservedBy': null,
        'reservedAt': null,
      });
      transaction.update(reservationRef, {
        'status': 'Cancelled',
        'cancelledAt': now,
      });
      transaction.set(reservationEventRef, {
        'type': 'cancelled',
        'status': 'Cancelled',
        'offerId': offerId,
        'itemId': itemId,
        'userId': reservedBuyerId,
        'actorId': sellerId,
        'actorRole': 'seller',
        'occurredAt': now,
      });
      transaction.update(orderRef, {
        'status': 'Cancelled',
        'updatedAt': now,
      });
      transaction.set(orderEventRef, {
        'type': 'cancelled',
        'orderId': orderId,
        'source': 'offer',
        'offerId': offerId,
        'itemId': itemId,
        'buyerId': reservedBuyerId,
        'sellerId': sellerId,
        'chatId': chatId,
        'status': 'Cancelled',
        'actorId': sellerId,
        'actorRole': 'seller',
        'occurredAt': now,
      });
      transaction.update(chatRef, {
        'offerItems': chatItems,
        'settlementBuyerConfirmed': false,
        'settlementSellerConfirmed': false,
        'updatedAt': now,
        'lastMessage': 'ألغى البائع حجز قطعة من العرض وأصبحت متاحة مرة أخرى',
      });
      buyerId = reservedBuyerId;
      itemName = itemData['name']?.toString() ?? 'قطعة من العرض';
    });

    if (buyerId != null) {
      await ChatService().notifyOfferReservationCancelled(
        buyerId: buyerId!,
        offerId: offerId,
        itemName: itemName ?? 'قطعة من العرض',
        chatId: 'offers_${buyerId}_${sellerId}',
      );
    }
  }

  bool isOfferActive(Offer offer) {
    final scheduledAt = offer.scheduledAt;

    if (scheduledAt == null) {
      return true;
    }

    return !DateTime.now().isBefore(scheduledAt);
  }
}
