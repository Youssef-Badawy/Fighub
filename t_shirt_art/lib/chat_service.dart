import 'company_firebase.dart';
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import 'notification_service.dart';
import 'worker_push_service.dart';

// Keep chat reservation updates and settlement history in one shared thread.
class ChatService {
  final FirebaseFirestore _firestore = CompanyFirebase.firestore;

  final FirebaseAuth _auth = FirebaseAuth.instance;

  final NotificationService _notificationService = NotificationService();

  final WorkerPushService _workerPushService = WorkerPushService();

  Future<void> _notifySafely({
    required String userId,
    required String title,
    required String message,
    String? productId,
    String? chatId,
  }) async {
    try {
      await _notificationService.addNotification(
        userId: userId,
        title: title,
        message: message,
        productId: productId,
        chatId: chatId,
      );
    } catch (error, stackTrace) {
      debugPrint('T-SHIRT ART CHAT NOTIFICATION ERROR: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  bool _matchesAuthoritativeItemDetails(
    Map<String, dynamic> chatItem,
    Map<String, dynamic> sourceData,
  ) {
    final sourceName = sourceData['name']?.toString().trim() ?? '';
    final sourcePrice = sourceData['price']?.toString().trim() ?? '';
    final chatName = chatItem['itemName']?.toString().trim() ?? '';
    final chatPrice = chatItem['price']?.toString().trim() ?? '';

    return sourceName.isNotEmpty &&
        sourcePrice.isNotEmpty &&
        chatName == sourceName &&
        chatPrice == sourcePrice;
  }

  void _dispatchMessageNotifications({
    required String recipientId,
    required String chatId,
    required String messageId,
    required String title,
    required String message,
    String? productId,
  }) {
    // Never hold the sender's chat UI open for notification delivery.
    unawaited(
      _notifySafely(
        userId: recipientId,
        title: title,
        message: message,
        productId: productId,
        chatId: chatId,
      ),
    );
    unawaited(
      _workerPushService
          .sendPush(
            userId: recipientId,
            chatId: chatId,
            messageId: messageId,
            title: title,
            message: message,
          )
          .catchError((Object error, StackTrace stackTrace) {
        debugPrint('T-SHIRT ART CHAT PUSH ERROR: $error');
        debugPrintStack(stackTrace: stackTrace);
      }),
    );
  }

  void _dispatchMessageNotificationsFromChat({
    required String chatId,
    required String senderId,
    required String messageId,
    required String title,
    required String message,
  }) {
    // Notification delivery runs after the message commit, never on its critical path.
    unawaited(() async {
      try {
        final snapshot = await CompanyFirebase.collection('chats').doc(chatId).get();
        if (!snapshot.exists) return;
        final data = snapshot.data() ?? <String, dynamic>{};
        final buyerId = data['buyerId'] as String? ?? '';
        final sellerId = data['sellerId'] as String? ?? '';
        if (senderId != buyerId && senderId != sellerId) return;
        final recipientId = senderId == buyerId ? sellerId : buyerId;
        if (recipientId.isEmpty || recipientId == senderId) return;
        _dispatchMessageNotifications(
          recipientId: recipientId,
          chatId: chatId,
          messageId: messageId,
          title: title,
          message: '${data['productName'] ?? 'T-Shirt Art'}: $message',
          productId: data['productId'] as String?,
        );
      } catch (error, stackTrace) {
        debugPrint('T-SHIRT ART BACKGROUND MESSAGE NOTIFICATION ERROR: $error');
        debugPrintStack(stackTrace: stackTrace);
      }
    }());
  }

  String? get currentUserId {
    return _auth.currentUser?.uid;
  }

  CollectionReference<Map<String, dynamic>> _messagesCollection(String chatId) {
    return CompanyFirebase.collection('chats').doc(chatId).collection('messages');
  }

  String createChatId({
    required String productId,
    required String buyerId,
    required String sellerId,
  }) {
    final participants = [buyerId, sellerId]..sort();

    return '${productId}_${participants[0]}_${participants[1]}';
  }

  String _resolveTypedChatId({
    required String buyerId,
    required String sellerId,
    required String chatType,
  }) {
    final prefix = switch (chatType) {
      'offers' => 'offers',
      'printing' => 'printing',
      'direct' => 'direct',
      _ => 'products',
    };

    // Keep each buyer-to-seller direction separate. The same two users may
    // buy from each other, and those orders must not share one account.
    return '${prefix}_${buyerId}_${sellerId}';
  }

  String chatTypeFor(Map<String, dynamic> chat) => _chatTypeOf(chat);

  String _chatTypeOf(Map<String, dynamic> chat) {
    final explicitType = chat['chatType'];
    if (explicitType is String && explicitType.isNotEmpty) {
      return explicitType;
    }

    final rawItems = chat['offerItems'];
    final sources = <String>{};
    if (rawItems is List) {
      for (final rawItem in rawItems.whereType<Map>()) {
        final source = rawItem['source'];
        if (source is String) sources.add(source);
      }
    }
    if (sources.contains('offer') && sources.contains('product')) {
      return 'legacy';
    }
    if (sources.contains('offer')) return 'offers';
    if (sources.contains('product')) return 'ordinary';

    final id = chat['id'] as String? ?? '';
    if (id.startsWith('direct_')) return 'direct';
    if (id.startsWith('offer_')) return 'legacy';
    return 'ordinary';
  }

  Future<String> getOrCreateChat({
    required String productId,
    required String productName,
    required String sellerId,
    String chatType = 'ordinary',
  }) async {
    final user = _auth.currentUser;

    if (user == null) {
      throw StateError('User must be signed in.');
    }
    if (productId.isEmpty) {
      throw ArgumentError('Product ID is required.');
    }
    if (sellerId.isEmpty) {
      throw ArgumentError('Seller ID is required.');
    }
    if (sellerId == user.uid) {
      throw StateError('You cannot start a chat with yourself.');
    }

    // Keep each marketplace type in its own buyer-seller conversation.
    final chatId = _resolveTypedChatId(
      buyerId: user.uid,
      sellerId: sellerId,
      chatType: chatType,
    );
    final chatReference = CompanyFirebase.collection('chats').doc(chatId);
    final chatDocument = await chatReference.get();
    if (chatDocument.exists) {
      final existingType = chatDocument.data()?['chatType'];
      if (existingType != null && existingType != chatType) {
        throw StateError('This conversation belongs to another marketplace type.');
      }
    }

    if (!chatDocument.exists) {
      await chatReference.set({
        'productId': 'combined_$chatId',
        'productName': chatType == 'printing'
            ? 'حساب مشتريات الطباعة'
            : 'حساب مشتريات المنتجات',
        'chatType': chatType,
        'buyerId': user.uid,
        'sellerId': sellerId,
        'participants': [user.uid, sellerId],
        'offerItems': <Map<String, dynamic>>[],
        'settlementBuyerConfirmed': false,
        'settlementSellerConfirmed': false,
        'settledOrders': <Map<String, dynamic>>[],
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
        'lastMessage': 'محادثة بخصوص $productName',
      });

      await _notifySafely(
        userId: sellerId,
        title: 'محادثة جديدة',
        message: 'بدأ مشتري محادثة بخصوص $productName.',
        productId: productId,
        chatId: chatId,
      );
    }

    return chatId;
  }

  Future<String> getOrCreateDirectChat({required String otherUserId}) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw StateError('User must be signed in.');
    }
    if (otherUserId.isEmpty || otherUserId == user.uid) {
      throw ArgumentError('A different user is required.');
    }

    // Direct messages have their own thread, separate from marketplace orders.
    final chatId = _resolveTypedChatId(
      buyerId: user.uid,
      sellerId: otherUserId,
      chatType: 'direct',
    );
    final reference = CompanyFirebase.collection('chats').doc(chatId);
    final snapshot = await reference.get();

    if (snapshot.exists) {
      final data = snapshot.data() ?? {};
      final participants = data['participants'];
      if (participants is! List ||
          !participants.contains(user.uid) ||
          !participants.contains(otherUserId) ||
          data['buyerId'] != user.uid ||
          data['sellerId'] != otherUserId) {
        throw StateError('Chat participants do not match this conversation.');
      }
      return chatId;
    }

    await reference.set({
      'productId': 'combined_$chatId',
      'productName': 'رسائل مباشرة',
      'chatType': 'direct',
      'buyerId': user.uid,
      'sellerId': otherUserId,
      'participants': [user.uid, otherUserId],
      'offerItems': <Map<String, dynamic>>[],
      'settlementBuyerConfirmed': false,
      'settlementSellerConfirmed': false,
      'settledOrders': <Map<String, dynamic>>[],
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
      'lastMessage': '',
    });

    return chatId;
  }

  /// Reserves an ordinary product and writes its purchase-chat projection
  /// in the same Firestore transaction. Product details always come from the
  /// source product document, never from a caller-provided snapshot.
  Future<String> reserveProductAndCreateChat({
    required String productId,
    required String sellerId,
  }) async {
    final user = _auth.currentUser;
    if (user == null || user.isAnonymous) {
      throw StateError('A registered buyer account is required.');
    }
    if (productId.isEmpty || sellerId.isEmpty || sellerId == user.uid) {
      throw ArgumentError('A valid product and seller are required.');
    }

    final productRef = CompanyFirebase.collection('products').doc(productId);
    final chatId = _resolveTypedChatId(
      buyerId: user.uid,
      sellerId: sellerId,
      chatType: 'ordinary',
    );
    final chatRef = CompanyFirebase.collection('chats').doc(chatId);
    final reservationRef = productRef.collection('reservations').doc(user.uid);
    final orderId = 'product_$productId';
    final orderRef = chatRef.collection('orders').doc(orderId);
    final eventRef = reservationRef.collection('events').doc();
    var addedNewItem = false;

    await _firestore.runTransaction((transaction) async {
      // Read every source and projection before writing any part of the lifecycle.
      final productSnapshot = await transaction.get(productRef);
      final chatSnapshot = await transaction.get(chatRef);
      final reservationSnapshot = await transaction.get(reservationRef);
      final orderSnapshot = await transaction.get(orderRef);
      if (!productSnapshot.exists) throw StateError('Product not found.');

      final product = productSnapshot.data()!;
      if (product['sellerId'] != sellerId ||
          product['isDeleted'] == true ||
          product['productType'] == 'print_order') {
        throw StateError('This product cannot be reserved.');
      }

      final status = product['status'] as String? ?? 'Available';
      final reservedBy = product['reservedBy'] as String?;
      final alreadyReservedByBuyer =
          status == 'Reserved' && reservedBy == user.uid;
      if (!alreadyReservedByBuyer &&
          (status != 'Available' ||
              (reservedBy != null && reservedBy.isNotEmpty))) {
        throw StateError('Product is no longer available.');
      }

      final existingReservation = reservationSnapshot.data();
      if (reservationSnapshot.exists &&
          existingReservation?['status'] == 'Active' &&
          !alreadyReservedByBuyer) {
        throw StateError('An active reservation already exists for this buyer.');
      }
      if (reservationSnapshot.exists &&
          existingReservation?['status'] == 'Settled') {
        throw StateError('A settled reservation cannot be rebooked.');
      }
      if (orderSnapshot.exists &&
          orderSnapshot.data()?['status'] == 'Settled') {
        throw StateError('A completed order cannot be rebooked.');
      }

      final sourceName = product['name']?.toString().trim() ?? '';
      final sourcePrice = product['price']?.toString().trim() ?? '';
      if (sourceName.isEmpty || sourcePrice.isEmpty) {
        throw StateError('Product details are incomplete.');
      }
      final rawImages = product['imagePaths'];
      final images = rawImages is List
          ? rawImages.whereType<String>()
              .map((url) => url.trim())
              .where((url) => url.isNotEmpty).toList()
          : <String>[];
      final legacyImage = product['imagePath']?.toString().trim() ?? '';
      if (images.isEmpty && legacyImage.isNotEmpty) {
        images.add(legacyImage);
      }

      final newItem = <String, dynamic>{
        'source': 'product',
        'productId': productId,
        'itemId': productId,
        'itemName': sourceName,
        'price': sourcePrice,
        'imagePaths': images,
        'reservedBy': user.uid,
        'status': 'Reserved',
      };

      final items = <Map<String, dynamic>>[];
      if (chatSnapshot.exists) {
        final chat = chatSnapshot.data()!;
        final participants = chat['participants'];
        if ((chat['chatType'] != null && chat['chatType'] != 'ordinary') ||
            chat['buyerId'] != user.uid ||
            chat['sellerId'] != sellerId ||
            participants is! List ||
            !participants.contains(user.uid) ||
            !participants.contains(sellerId)) {
          throw StateError('Chat participants do not match.');
        }
        final rawItems = chat['offerItems'];
        if (rawItems is List) {
          items.addAll(
            rawItems.whereType<Map>()
                .map((item) => Map<String, dynamic>.from(item)),
          );
        }
      }

      final existingIndex = items.indexWhere(
        (item) => item['source'] == 'product' &&
            item['productId'] == productId,
      );
      if (existingIndex >= 0) {
        final existing = items[existingIndex];
        if (existing['status'] == 'Sold') {
          throw StateError('This product already belongs to a completed sale.');
        }
        if (existing['status'] != 'Reserved' &&
            existing['status'] != 'Cancelled') {
          throw StateError('The existing purchase item has an invalid state.');
        }
        items[existingIndex] = newItem;
        addedNewItem = existing['status'] != 'Reserved';
      } else {
        items.add(newItem);
        addedNewItem = true;
      }

      if (!alreadyReservedByBuyer) {
        transaction.update(productRef, {
          'status': 'Reserved',
          'reservedBy': user.uid,
          'reservedAt': FieldValue.serverTimestamp(),
        });
      }

      final now = FieldValue.serverTimestamp();
      final reservationData = <String, dynamic>{
        'productId': productId,
        'buyerId': user.uid,
        'sellerId': sellerId,
        'chatId': chatId,
        'status': 'Active',
        'updatedAt': now,
      };
      if (!reservationSnapshot.exists) {
        reservationData['createdAt'] = now;
      }
      final ledgerAlreadyActive =
          reservationSnapshot.exists && existingReservation?['status'] == 'Active';
      if (!ledgerAlreadyActive) {
        transaction.set(reservationRef, reservationData,
            SetOptions(merge: true));
        transaction.set(eventRef, {
          'type': alreadyReservedByBuyer ? 'legacy_adopted' : 'reserved',
          'status': 'Active',
          'productId': productId,
          'buyerId': user.uid,
          'sellerId': sellerId,
          'actorId': user.uid,
          'actorRole': 'buyer',
          'occurredAt': now,
        });
      }
      if (!orderSnapshot.exists ||
          orderSnapshot.data()?['status'] != 'Reserved') {
        transaction.set(orderRef, {
          'orderId': orderId,
          'source': 'product',
          'productId': productId,
          'buyerId': user.uid,
          'sellerId': sellerId,
          'chatId': chatId,
          'itemName': sourceName,
          'price': sourcePrice,
          'imagePaths': images,
          'status': 'Reserved',
          if (!orderSnapshot.exists) 'createdAt': now,
          'updatedAt': now,
        }, SetOptions(merge: true));
      }

      if (chatSnapshot.exists) {
        transaction.update(chatRef, {
          'offerItems': items,
          'settlementBuyerConfirmed': false,
          'settlementSellerConfirmed': false,
          'updatedAt': FieldValue.serverTimestamp(),
          'lastMessage': 'تم حجز $sourceName',
        });
      } else {
        transaction.set(chatRef, {
          'productId': 'combined_$chatId',
          'productName': 'حساب مشتريات المنتجات',
          'chatType': 'ordinary',
          'buyerId': user.uid,
          'sellerId': sellerId,
          'participants': [user.uid, sellerId],
          'offerItems': items,
          'settlementBuyerConfirmed': false,
          'settlementSellerConfirmed': false,
          'settledOrders': <Map<String, dynamic>>[],
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
          'lastMessage': 'تم حجز $sourceName',
        });
        addedNewItem = true;
      }
    });

    if (addedNewItem) {
      await _notifySafely(
        userId: sellerId,
        title: 'حجز منتج جديد',
        message: 'تم حجز منتج بواسطة مشتري.',
        productId: productId,
        chatId: chatId,
      );
    }
    return chatId;
  }

  Future<String> addReservedProductToChat({
    required String productId,
    required String productName,
    required String price,
    required List<String> imagePaths,
    required String sellerId,
    String chatType = 'ordinary',
  }) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw StateError('User must be signed in.');
    }
    if (productId.isEmpty || sellerId.isEmpty) {
      throw ArgumentError('Product ID and seller ID are required.');
    }
    if (user.uid == sellerId) {
      throw StateError('You cannot reserve your own product.');
    }

    final chatId = _resolveTypedChatId(
      buyerId: user.uid,
      sellerId: sellerId,
      chatType: chatType,
    );
    final ref = CompanyFirebase.collection('chats').doc(chatId);
    final newItem = <String, dynamic>{
      'source': 'product',
      'productId': productId,
      'itemId': productId,
      'itemName': productName,
      'price': price,
      'imagePaths': imagePaths,
      'reservedBy': user.uid,
      'status': 'Reserved',
    };

    var addedNewItem = false;

    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(ref);

      if (!snapshot.exists) {
        transaction.set(ref, {
          'productId': 'combined_$chatId',
          'productName': chatType == 'printing'
              ? 'حساب مشتريات الطباعة'
              : 'حساب مشتريات المنتجات',
          'chatType': chatType,
          'buyerId': user.uid,
          'sellerId': sellerId,
          'participants': [user.uid, sellerId],
          'offerItems': [newItem],
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
          'lastMessage': 'تم حجز $productName',
        });
        addedNewItem = true;
        return;
      }

      final data = snapshot.data()!;
      if ((data['chatType'] != null && data['chatType'] != chatType) ||
          data['buyerId'] != user.uid ||
          data['sellerId'] != sellerId ||
          data['participants'] is! List ||
          !(data['participants'] as List).contains(user.uid) ||
          !(data['participants'] as List).contains(sellerId)) {
        throw StateError('Chat participants do not match.');
      }

      final rawItems = data['offerItems'];
      final items = rawItems is List
          ? rawItems
                .whereType<Map>()
                .map((item) => Map<String, dynamic>.from(item))
                .toList()
          : <Map<String, dynamic>>[];

      final existingIndex = items.indexWhere(
        (item) => item['source'] == 'product' && item['productId'] == productId,
      );

      if (existingIndex >= 0) {
        if (items[existingIndex]['status'] != 'Cancelled') {
          return;
        }
        items[existingIndex] = newItem;
      } else {
        items.add(newItem);
      }

      transaction.update(ref, {
        'offerItems': items,
        'settlementBuyerConfirmed': false,
        'settlementSellerConfirmed': false,
        'updatedAt': FieldValue.serverTimestamp(),
        'lastMessage': 'تم حجز $productName',
      });
      addedNewItem = true;
    });

    if (addedNewItem) {
      await _notifySafely(
        userId: sellerId,
        title: 'حجز منتج جديد',
        message: 'تم حجز $productName بواسطة مشتري.',
        productId: productId,
        chatId: chatId,
      );
    }

    return chatId;
  }

  /// Allows the product owner to cancel an active buyer reservation.
  /// Product and ordinary-chat history are updated in one Firestore transaction.
  Future<void> cancelReservedProductBySeller({
    required String productId,
    required String buyerId,
  }) async {
    final user = _auth.currentUser;
    if (user == null || user.isAnonymous) {
      throw StateError('A registered seller account is required.');
    }
    if (productId.isEmpty || buyerId.isEmpty || buyerId == user.uid) {
      throw ArgumentError('A valid product and buyer are required.');
    }

    final productRef = CompanyFirebase.collection('products').doc(productId);
    final chatId = _resolveTypedChatId(
      buyerId: buyerId,
      sellerId: user.uid,
      chatType: 'ordinary',
    );
    final chatRef = CompanyFirebase.collection('chats').doc(chatId);
    final reservationRef = productRef.collection('reservations').doc(buyerId);
    final orderRef = chatRef.collection('orders').doc('product_$productId');
    final eventRef = reservationRef.collection('events').doc();

    await _firestore.runTransaction((transaction) async {
      final productSnapshot = await transaction.get(productRef);
      final chatSnapshot = await transaction.get(chatRef);
      final reservationSnapshot = await transaction.get(reservationRef);
      final orderSnapshot = await transaction.get(orderRef);
      if (!productSnapshot.exists) throw StateError('Product not found.');

      final product = productSnapshot.data()!;
      final reservationData = reservationSnapshot.data();
      if (reservationSnapshot.exists &&
          (reservationData?['status'] != 'Active' ||
              reservationData?['buyerId'] != buyerId ||
              reservationData?['sellerId'] != user.uid ||
              reservationData?['productId'] != productId)) {
        throw StateError('The reservation ledger does not match this cancellation.');
      }
      if (orderSnapshot.exists &&
          (orderSnapshot.data()?['status'] != 'Reserved' ||
              orderSnapshot.data()?['buyerId'] != buyerId ||
              orderSnapshot.data()?['sellerId'] != user.uid)) {
        throw StateError('The normalized order does not match this cancellation.');
      }
      if (product['sellerId'] != user.uid ||
          product['status'] != 'Reserved' ||
          product['reservedBy'] != buyerId ||
          product['isDeleted'] == true) {
        throw StateError('The active reservation does not match this seller and buyer.');
      }

      if (!chatSnapshot.exists) {
        throw StateError(
          'Cannot cancel this reservation because its purchase chat is missing.',
        );
      }

      final chat = chatSnapshot.data()!;
      if (chat['buyerId'] != buyerId || chat['sellerId'] != user.uid) {
        throw StateError('Chat participants do not match this reservation.');
      }
      final rawItems = chat['offerItems'];
      final items = rawItems is List
          ? rawItems.whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item)).toList()
          : <Map<String, dynamic>>[];
      final activeItemIndex = items.indexWhere(
        (item) =>
            item['source'] == 'product' &&
            item['productId'] == productId &&
            item['reservedBy'] == buyerId &&
            item['status'] == 'Reserved',
      );
      if (activeItemIndex < 0) {
        throw StateError(
          'Cannot cancel this reservation because the active chat item is missing or inconsistent.',
        );
      }

      // Validate both sides before writing either document. A stale or forged
      // product reservation must never be released without its matching chat item.
      items[activeItemIndex]['status'] = 'Cancelled';
      final now = FieldValue.serverTimestamp();
      transaction.update(productRef, {
        'status': 'Available',
        'reservedBy': null,
        'reservedAt': null,
        'updatedAt': now,
      });
      transaction.set(reservationRef, {
        'productId': productId,
        'buyerId': buyerId,
        'sellerId': user.uid,
        'chatId': chatId,
        'status': 'Cancelled',
        if (!reservationSnapshot.exists) 'createdAt': now,
        'updatedAt': now,
      }, SetOptions(merge: true));
      transaction.set(eventRef, {
        'type': reservationSnapshot.exists ? 'cancelled' : 'legacy_cancelled',
        'status': 'Cancelled',
        'productId': productId,
        'buyerId': buyerId,
        'sellerId': user.uid,
        'actorId': _auth.currentUser!.uid,
        'actorRole': 'seller',
        'occurredAt': now,
      });
      transaction.set(orderRef, {
        'orderId': 'product_$productId',
        'source': 'product',
        'productId': productId,
        'buyerId': buyerId,
        'sellerId': user.uid,
        'chatId': chatId,
        'status': 'Cancelled',
        if (!orderSnapshot.exists) 'createdAt': now,
        'updatedAt': now,
      }, SetOptions(merge: true));
      transaction.update(chatRef, {
        'offerItems': items,
        'settlementBuyerConfirmed': false,
        'settlementSellerConfirmed': false,
        'updatedAt': FieldValue.serverTimestamp(),
        'lastMessage': 'ألغى البائع حجز المنتج وأصبح متاحًا مرة أخرى',
      });
    });

    await _notifySafely(
      userId: buyerId,
      title: 'تم إلغاء حجز المنتج',
      message: 'قام البائع بإلغاء حجز المنتج وأصبح متاحًا مرة أخرى.',
      productId: productId,
      chatId: chatId,
    );
  }

  /// Cancels the current buyer's ordinary-product reservation together with
  /// its chat projection. Neither side is changed unless both records match.
  Future<void> cancelReservedProductByBuyer({
    required String productId,
    required String sellerId,
  }) async {
    final user = _auth.currentUser;
    if (user == null || user.isAnonymous) {
      throw StateError('A registered buyer account is required.');
    }
    if (productId.isEmpty || sellerId.isEmpty || sellerId == user.uid) {
      throw ArgumentError('A valid product and seller are required.');
    }

    final productRef = CompanyFirebase.collection('products').doc(productId);
    final chatId = _resolveTypedChatId(
      buyerId: user.uid,
      sellerId: sellerId,
      chatType: 'ordinary',
    );
    final chatRef = CompanyFirebase.collection('chats').doc(chatId);
    final reservationRef = productRef.collection('reservations').doc(user.uid);
    final orderRef = chatRef.collection('orders').doc('product_$productId');
    final eventRef = reservationRef.collection('events').doc();

    await _firestore.runTransaction((transaction) async {
      final productSnapshot = await transaction.get(productRef);
      final chatSnapshot = await transaction.get(chatRef);
      final reservationSnapshot = await transaction.get(reservationRef);
      final orderSnapshot = await transaction.get(orderRef);
      if (!productSnapshot.exists || !chatSnapshot.exists) {
        throw StateError('The active reservation or its purchase chat is missing.');
      }

      final product = productSnapshot.data()!;
      final reservationData = reservationSnapshot.data();
      if (reservationSnapshot.exists &&
          (reservationData?['status'] != 'Active' ||
              reservationData?['buyerId'] != user.uid ||
              reservationData?['sellerId'] != sellerId ||
              reservationData?['productId'] != productId)) {
        throw StateError('The reservation ledger does not match this cancellation.');
      }
      if (orderSnapshot.exists &&
          (orderSnapshot.data()?['status'] != 'Reserved' ||
              orderSnapshot.data()?['buyerId'] != user.uid ||
              orderSnapshot.data()?['sellerId'] != sellerId)) {
        throw StateError('The normalized order does not match this cancellation.');
      }
      if (product['sellerId'] != sellerId ||
          product['status'] != 'Reserved' ||
          product['reservedBy'] != user.uid ||
          product['isDeleted'] == true) {
        throw StateError('You do not own an active reservation for this product.');
      }

      final chat = chatSnapshot.data()!;
      if (chat['buyerId'] != user.uid || chat['sellerId'] != sellerId) {
        throw StateError('Chat participants do not match this reservation.');
      }
      final rawItems = chat['offerItems'];
      final items = rawItems is List
          ? rawItems.whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item)).toList()
          : <Map<String, dynamic>>[];
      final activeItemIndex = items.indexWhere(
        (item) =>
            item['source'] == 'product' &&
            item['productId'] == productId &&
            item['reservedBy'] == user.uid &&
            item['status'] == 'Reserved',
      );
      if (activeItemIndex < 0) {
        throw StateError(
          'Cannot cancel this reservation because its active chat item is missing or inconsistent.',
        );
      }

      items[activeItemIndex]['status'] = 'Cancelled';
      final now = FieldValue.serverTimestamp();
      transaction.update(productRef, {
        'status': 'Available',
        'reservedBy': null,
        'reservedAt': null,
        'updatedAt': now,
      });
      transaction.set(reservationRef, {
        'productId': productId,
        'buyerId': user.uid,
        'sellerId': sellerId,
        'chatId': chatId,
        'status': 'Cancelled',
        if (!reservationSnapshot.exists) 'createdAt': now,
        'updatedAt': now,
      }, SetOptions(merge: true));
      transaction.set(eventRef, {
        'type': reservationSnapshot.exists ? 'cancelled' : 'legacy_cancelled',
        'status': 'Cancelled',
        'productId': productId,
        'buyerId': user.uid,
        'sellerId': sellerId,
        'actorId': _auth.currentUser!.uid,
        'actorRole': 'buyer',
        'occurredAt': now,
      });
      transaction.set(orderRef, {
        'orderId': 'product_$productId',
        'source': 'product',
        'productId': productId,
        'buyerId': user.uid,
        'sellerId': sellerId,
        'chatId': chatId,
        'status': 'Cancelled',
        if (!orderSnapshot.exists) 'createdAt': now,
        'updatedAt': now,
      }, SetOptions(merge: true));
      transaction.update(chatRef, {
        'offerItems': items,
        'settlementBuyerConfirmed': false,
        'settlementSellerConfirmed': false,
        'updatedAt': FieldValue.serverTimestamp(),
        'lastMessage': 'ألغى المشتري حجز المنتج وأصبح متاحًا مرة أخرى',
      });
    });

    await _notifySafely(
      userId: sellerId,
      title: 'ألغى المشتري حجز المنتج',
      message: 'ألغى المشتري حجز المنتج وأصبح متاحًا مرة أخرى.',
      productId: productId,
      chatId: chatId,
    );
  }

  Future<void> removeReservedProductFromChat({
    required String productId,
    required String sellerId,
  }) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw StateError('User must be signed in.');
    }
    if (productId.isEmpty || sellerId.isEmpty || user.uid == sellerId) {
      return;
    }

    final chatId = _resolveTypedChatId(
      buyerId: user.uid,
      sellerId: sellerId,
      chatType: 'ordinary',
    );
    final reference = CompanyFirebase.collection('chats').doc(chatId);

    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(reference);
      if (!snapshot.exists) {
        return;
      }

      final data = snapshot.data()!;
      final rawItems = data['offerItems'];
      final items = rawItems is List
          ? rawItems
                .whereType<Map>()
                .map((item) => Map<String, dynamic>.from(item))
                .toList()
          : <Map<String, dynamic>>[];

      var changed = false;
      for (final item in items) {
        if (item['source'] == 'product' &&
            item['productId'] == productId &&
            item['status'] == 'Reserved') {
          item['status'] = 'Cancelled';
          changed = true;
        }
      }

      if (changed) {
        transaction.update(reference, {
          'offerItems': items,
          'settlementBuyerConfirmed': false,
          'settlementSellerConfirmed': false,
          'updatedAt': FieldValue.serverTimestamp(),
          'lastMessage': 'تم إلغاء حجز منتج',
        });
      }
    });
  }

  Future<void> notifyOfferReservation({
    required String sellerId,
    required String offerId,
    required String itemName,
    required String chatId,
  }) async {
    await _notifySafely(
      userId: sellerId,
      title: 'حجز قطعة جديدة',
      message: 'تم حجز $itemName من العرض.',
      productId: 'offer_$offerId',
      chatId: chatId,
    );
  }

  Future<void> notifyOfferReservationCancelled({
    required String buyerId,
    required String offerId,
    required String itemName,
    required String chatId,
  }) async {
    await _notifySafely(
      userId: buyerId,
      title: 'تم إلغاء حجز قطعة من العرض',
      message: 'ألغى البائع حجز $itemName، وأصبحت القطعة متاحة مرة أخرى.',
      productId: 'offer_$offerId',
      chatId: chatId,
    );
  }

  Future<String> addReservedOfferItemToChat({
    required String offerId,
    required String itemId,
    required String itemName,
    required String price,
    required List<String> imagePaths,
    required String sellerId,
  }) async {
    final user = _auth.currentUser;
    if (user == null) throw StateError('User must be signed in.');
    if (offerId.isEmpty || itemId.isEmpty || sellerId.isEmpty) {
      throw ArgumentError('Offer, item, and seller IDs are required.');
    }
    if (user.uid == sellerId) {
      throw StateError('Buyer and seller must be different.');
    }

    final chatId = _resolveTypedChatId(
      buyerId: user.uid,
      sellerId: sellerId,
      chatType: 'offers',
    );
    final ref = CompanyFirebase.collection('chats').doc(chatId);
    final saleRef = ref.collection('sales').doc('offer_${offerId}_${itemId}');
    final newItem = <String, dynamic>{
      'source': 'offer',
      'offerId': offerId,
      'itemId': itemId,
      'itemName': itemName,
      'price': price,
      'imagePaths': imagePaths,
      'reservedBy': user.uid,
      'status': 'Reserved',
    };

    var added = false;

    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(ref);
      final saleSnapshot = await transaction.get(saleRef);
      if (saleSnapshot.exists) return;

      if (!snapshot.exists) {
        transaction.set(ref, {
          'productId': 'combined_$chatId',
          'productName': 'حساب مشتريات العروض',
          'chatType': 'offers',
          'buyerId': user.uid,
          'sellerId': sellerId,
          'participants': [user.uid, sellerId],
          'offerItems': [newItem],
          'settlementBuyerConfirmed': false,
          'settlementSellerConfirmed': false,
          'settledOrders': [],
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
          'lastMessage': 'تم حجز $itemName',
        });
        added = true;
        return;
      }

      final data = snapshot.data()!;
      final rawParticipants = data['participants'];
      if ((data['chatType'] != null && data['chatType'] != 'offers') ||
          data['buyerId'] != user.uid ||
          data['sellerId'] != sellerId ||
          rawParticipants is! List ||
          !rawParticipants.contains(user.uid) ||
          !rawParticipants.contains(sellerId)) {
        throw StateError('Chat participants do not match.');
      }

      final rawItems = data['offerItems'];
      final items = rawItems is List
          ? rawItems
                .whereType<Map>()
                .map((item) => Map<String, dynamic>.from(item))
                .toList()
          : <Map<String, dynamic>>[];

      final index = items.indexWhere(
        (item) => item['offerId'] == offerId && item['itemId'] == itemId,
      );

      if (index >= 0) {
        final existing = items[index];
        if (existing['status'] != 'Cancelled') {
          return;
        }
        items[index] = newItem;
      } else {
        items.add(newItem);
      }

      transaction.update(ref, {
        'offerItems': items,
        'settlementBuyerConfirmed': false,
        'settlementSellerConfirmed': false,
        'updatedAt': FieldValue.serverTimestamp(),
        'lastMessage': 'تم حجز $itemName',
      });
      added = true;
    });

    if (added) {
      await _notifySafely(
        userId: sellerId,
        title: 'حجز قطعة جديدة',
        message: 'تم حجز $itemName من العرض.',
        productId: 'offer_$offerId',
        chatId: chatId,
      );
    }
    return chatId;
  }

  Future<void> removeReservedOfferItemFromChat({
    required String offerId,
    required String itemId,
    required String sellerId,
  }) async {
    final user = _auth.currentUser;
    if (user == null) throw StateError('User must be signed in.');
    if (offerId.isEmpty || itemId.isEmpty || sellerId.isEmpty) return;

    final chatId = _resolveTypedChatId(
      buyerId: user.uid,
      sellerId: sellerId,
      chatType: 'offers',
    );
    final ref = CompanyFirebase.collection('chats').doc(chatId);

    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(ref);
      if (!snapshot.exists) return;

      final data = snapshot.data()!;
      final rawItems = data['offerItems'];
      final items = rawItems is List
          ? rawItems
                .whereType<Map>()
                .map((item) => Map<String, dynamic>.from(item))
                .toList()
          : <Map<String, dynamic>>[];

      var changed = false;
      for (final item in items) {
        if (item['offerId'] == offerId &&
            item['itemId'] == itemId &&
            item['status'] != 'Cancelled') {
          item['status'] = 'Cancelled';
          changed = true;
        }
      }

      if (changed) {
        transaction.update(ref, {
          'offerItems': items,
          'settlementBuyerConfirmed': false,
          'settlementSellerConfirmed': false,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
    });
  }

  Future<bool> confirmSettlement({required String chatId}) async {
    final user = _auth.currentUser;
    if (user == null) throw StateError('User must be signed in.');
    if (chatId.isEmpty) throw ArgumentError('Chat ID is required.');

    final ref = CompanyFirebase.collection('chats').doc(chatId);
    var bothConfirmed = false;

    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(ref);
      if (!snapshot.exists) throw StateError('Chat not found.');

      final data = snapshot.data()!;
      final buyerId = data['buyerId'] as String? ?? '';
      final sellerId = data['sellerId'] as String? ?? '';
      if (user.uid != buyerId && user.uid != sellerId) {
        throw StateError('Only chat participants can confirm settlement.');
      }

      final chatType = _chatTypeOf({...data, 'id': chatId});
      if (chatType == 'direct' || chatType == 'legacy') {
        throw StateError('Settlement is unavailable for this conversation type.');
      }

      final expectedSource = chatType == 'offers' ? 'offer' : 'product';
      final rawItems = data['offerItems'];
      final items = rawItems is List
          ? rawItems.whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item)).toList()
          : <Map<String, dynamic>>[];
      final activeItems = items.where((item) =>
          item['source'] == expectedSource && item['status'] == 'Reserved').toList();

      if (activeItems.isEmpty) {
        throw StateError('There are no active reserved items in this account.');
      }

      var buyerConfirmed = data['settlementBuyerConfirmed'] == true;
      var sellerConfirmed = data['settlementSellerConfirmed'] == true;
      if (user.uid == buyerId) {
        if (buyerConfirmed) throw StateError('Buyer already confirmed.');
        buyerConfirmed = true;
      } else {
        if (sellerConfirmed) throw StateError('Seller already confirmed.');
        sellerConfirmed = true;
      }
      bothConfirmed = buyerConfirmed && sellerConfirmed;

      transaction.update(ref, {
        if (user.uid == buyerId)
          'settlementBuyerConfirmed': true
        else
          'settlementSellerConfirmed': true,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });

    return bothConfirmed;
  }

  Future<void> markOfferItemSold({
    required String chatId,
    required String itemId,
    required String source,
    String? offerId,
    String? productId,
  }) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw StateError('User must be signed in.');
    }
    if (chatId.isEmpty || itemId.isEmpty) {
      throw ArgumentError('Chat ID and item ID are required.');
    }

    final chatRef = CompanyFirebase.collection('chats').doc(chatId);

    await _firestore.runTransaction((transaction) async {
      final chatSnapshot = await transaction.get(chatRef);
      if (!chatSnapshot.exists) {
        throw StateError('Chat not found.');
      }

      final chat = chatSnapshot.data()!;
      final buyerId = chat['buyerId'] as String? ?? '';
      final sellerId = chat['sellerId'] as String? ?? '';

      if (user.uid != sellerId) {
        throw StateError('Only the seller can mark an item as sold.');
      }
      if (buyerId.isEmpty || buyerId == sellerId) {
        throw StateError('Invalid buyer or seller.');
      }

      final rawItems = chat['offerItems'];
      final items = rawItems is List
          ? rawItems
                .whereType<Map>()
                .map((item) => Map<String, dynamic>.from(item))
                .toList()
          : <Map<String, dynamic>>[];

      final index = items.indexWhere((item) {
        if (item['itemId'] != itemId ||
            item['status'] != 'Reserved' ||
            item['source'] != source) {
          return false;
        }
        if (source == 'offer') return item['offerId'] == offerId;
        if (source == 'product') {
          return (item['productId'] as String? ?? item['itemId']) ==
              (productId ?? itemId);
        }
        return false;
      });

      if (index == -1) {
        throw StateError('This item is not actively reserved in this chat.');
      }

      final selected = Map<String, dynamic>.from(items[index]);
      if (selected['reservedBy'] != buyerId) {
        throw StateError('Invalid item reservation details.');
      }

      final itemSource = selected['source'];
      late DocumentReference<Map<String, dynamic>> offerItemRef;
      late DocumentReference<Map<String, dynamic>> offerReservationRef;
      late DocumentSnapshot<Map<String, dynamic>> offerSnapshot;
      late DocumentSnapshot<Map<String, dynamic>> offerReservationSnapshot;
      late DocumentSnapshot<Map<String, dynamic>> offerSaleSnapshot;
      late DocumentReference<Map<String, dynamic>> offerSaleRef;
      late DocumentSnapshot<Map<String, dynamic>> offerOrderSnapshot;
      late DocumentReference<Map<String, dynamic>> offerOrderRef;
      late DocumentReference<Map<String, dynamic>> offerOrderEventRef;
      late DocumentSnapshot<Map<String, dynamic>> sourceSnapshot;
      late DocumentSnapshot<Map<String, dynamic>> ordinaryReservationSnapshot;
      late DocumentSnapshot<Map<String, dynamic>> ordinaryOrderSnapshot;
      late DocumentSnapshot<Map<String, dynamic>> ordinarySaleSnapshot;
      late DocumentReference<Map<String, dynamic>> ordinaryProductRef;
      late DocumentReference<Map<String, dynamic>> ordinaryReservationRef;
      late DocumentReference<Map<String, dynamic>> ordinaryEventRef;
      late DocumentReference<Map<String, dynamic>> ordinaryOrderRef;
      late DocumentReference<Map<String, dynamic>> ordinarySaleRef;

      if (itemSource == 'offer') {
        final offerId = selected['offerId'] as String? ?? '';
        if (offerId.isEmpty) {
          throw StateError('Offer item information is incomplete.');
        }
        final offerDocumentRef = CompanyFirebase.collection('offers').doc(offerId);
        offerItemRef = offerDocumentRef.collection('items').doc(itemId);
        offerReservationRef =
            offerItemRef.collection('reservations').doc(buyerId);
        final offerOrderId = 'offer_${offerId}_${itemId}';
        offerOrderRef = chatRef.collection('orders').doc(offerOrderId);
        offerOrderEventRef = offerOrderRef.collection('events').doc();
        offerSaleRef = chatRef.collection('sales').doc(offerOrderId);
        offerSnapshot = await transaction.get(offerDocumentRef);
        sourceSnapshot = await transaction.get(offerItemRef);
        offerReservationSnapshot = await transaction.get(offerReservationRef);
        offerSaleSnapshot = await transaction.get(offerSaleRef);
        offerOrderSnapshot = await transaction.get(offerOrderRef);
      } else if (itemSource == 'product') {
        final productId = selected['productId'] as String? ?? itemId;
        if (productId.isEmpty) {
          throw StateError('Product information is incomplete.');
        }
        final productDocumentRef =
            CompanyFirebase.collection('products').doc(productId);
        final reservationDocumentRef =
            productDocumentRef.collection('reservations').doc(buyerId);
        final orderDocumentRef =
            chatRef.collection('orders').doc('product_$productId');
        final saleDocumentRef =
            chatRef.collection('sales').doc('product_$productId');
        final eventDocumentRef =
            reservationDocumentRef.collection('events').doc();
        sourceSnapshot = await transaction.get(productDocumentRef);
        ordinaryProductRef = productDocumentRef;
        ordinaryReservationRef = reservationDocumentRef;
        ordinaryOrderRef = orderDocumentRef;
        ordinarySaleRef = saleDocumentRef;
        ordinaryEventRef = eventDocumentRef;
        ordinaryReservationSnapshot =
            await transaction.get(reservationDocumentRef);
        ordinaryOrderSnapshot = await transaction.get(orderDocumentRef);
        ordinarySaleSnapshot = await transaction.get(saleDocumentRef);
      } else {
        throw StateError('Unsupported reserved item type.');
      }

      if (!sourceSnapshot.exists) {
        throw StateError('Reserved item no longer exists.');
      }

      final sourceData = sourceSnapshot.data()!;
      if (sourceData['status'] != 'Reserved' ||
          sourceData['reservedBy'] != buyerId) {
        throw StateError('The reservation is no longer active.');
      }

      if (itemSource == 'offer') {
        if (!offerSnapshot.exists ||
            offerSnapshot.data()?['sellerId'] != sellerId) {
          throw StateError('This offer does not belong to the chat seller.');
        }
        final reservation = offerReservationSnapshot.data();
        if (reservation == null ||
            reservation['userId'] != buyerId ||
            reservation['status'] != 'Active') {
          throw StateError('The offer reservation is no longer active.');
        }
        if (offerSaleSnapshot.exists) {
          throw StateError('A sale record already exists for this offer item.');
        }
        if (offerOrderSnapshot.exists) {
          final order = offerOrderSnapshot.data() ?? {};
          if (order['source'] != 'offer' ||
              order['offerId'] != selected['offerId'] ||
              order['itemId'] != itemId ||
              order['buyerId'] != buyerId ||
              order['sellerId'] != sellerId ||
              order['chatId'] != chatId ||
              order['status'] != 'Reserved') {
            throw StateError('The normalized offer order is no longer active.');
          }
        }
      } else {
        if (sourceData['sellerId'] != sellerId) {
          throw StateError('This product does not belong to the chat seller.');
        }
        final ledgerExists = ordinaryReservationSnapshot.exists;
        final orderExists = ordinaryOrderSnapshot.exists;
        if (ledgerExists != orderExists) {
          throw StateError('The reservation ledger and normalized order are inconsistent.');
        }
        if (ledgerExists &&
            (ordinaryReservationSnapshot.data()?['status'] != 'Active' ||
                ordinaryReservationSnapshot.data()?['buyerId'] != buyerId ||
                ordinaryReservationSnapshot.data()?['sellerId'] != sellerId ||
                ordinaryReservationSnapshot.data()?['productId'] !=
                    (selected['productId'] as String? ?? itemId) ||
                ordinaryOrderSnapshot.data()?['status'] != 'Reserved')) {
          throw StateError('The ordinary reservation is no longer active.');
        }
      }

      if (!_matchesAuthoritativeItemDetails(selected, sourceData)) {
        throw StateError('The reserved item price or name changed. Refresh the reservation before selling.');
      }

      selected['status'] = 'Settled';
      selected['soldTo'] = buyerId;
      selected['soldAt'] = Timestamp.now();
      items[index] = selected;

      if (itemSource == 'offer') {
        final now = FieldValue.serverTimestamp();
        transaction.update(offerItemRef, {
          'status': 'Sold',
          'soldTo': buyerId,
          'soldAt': now,
        });
        transaction.update(offerReservationRef, {
          'status': 'Settled',
          'settledAt': now,
        });
        final offerOrderData = <String, dynamic>{
          'orderId': 'offer_${selected['offerId']}_${selected['itemId']}',
          'source': 'offer',
          'offerId': selected['offerId'],
          'itemId': selected['itemId'],
          'buyerId': buyerId,
          'sellerId': sellerId,
          'chatId': chatId,
          'itemName': sourceData['name'],
          'price': sourceData['price'],
          'imagePaths': sourceData['imagePaths'] ?? <String>[],
          'status': 'Settled',
          'updatedAt': now,
          if (!offerOrderSnapshot.exists) 'createdAt': now,
        };
        if (offerOrderSnapshot.exists) {
          transaction.update(offerOrderRef, {
            'status': 'Settled',
            'updatedAt': now,
          });
        } else {
          transaction.set(offerOrderRef, offerOrderData);
        }
        transaction.set(offerOrderEventRef, {
          'type': 'settled',
          'orderId': 'offer_${selected['offerId']}_${selected['itemId']}',
          'source': 'offer',
          'offerId': selected['offerId'],
          'itemId': selected['itemId'],
          'buyerId': buyerId,
          'sellerId': sellerId,
          'chatId': chatId,
          'status': 'Settled',
          'actorId': user.uid,
          'actorRole': 'seller',
          'occurredAt': now,
        });
        transaction.set(offerSaleRef, {
          'saleId': 'offer_${selected['offerId']}_${selected['itemId']}',
          'source': 'offer',
          'offerId': selected['offerId'],
          'itemId': selected['itemId'],
          'buyerId': buyerId,
          'sellerId': sellerId,
          'chatId': chatId,
          'itemName': selected['itemName'],
          'price': selected['price'],
          'imagePaths': sourceData['imagePaths'] ?? <String>[],
          'status': 'Settled',
          'soldAt': now,
          'createdAt': now,
        });
      } else {
        final now = FieldValue.serverTimestamp();
        if (ordinarySaleSnapshot.exists) {
          throw StateError('A sale record already exists for this product reservation.');
        }
        transaction.update(ordinaryProductRef, {
          'status': 'Sold',
          'soldTo': buyerId,
          'soldAt': now,
        });
        final ledgerExists = ordinaryReservationSnapshot.exists;
        final productId = selected['productId'] as String? ?? itemId;
        transaction.set(ordinaryReservationRef, {
          'productId': productId,
          'buyerId': buyerId,
          'sellerId': sellerId,
          'chatId': chatId,
          'status': 'Settled',
          if (!ledgerExists) 'createdAt': now,
          'updatedAt': now,
        }, SetOptions(merge: true));
        transaction.set(ordinaryEventRef, {
          'type': ledgerExists ? 'settled' : 'legacy_settled',
          'status': 'Settled',
          'productId': productId,
          'buyerId': buyerId,
          'sellerId': sellerId,
          'actorId': user.uid,
          'actorRole': 'seller',
          'occurredAt': now,
        });
        transaction.set(ordinaryOrderRef, {
          'orderId': 'product_$productId',
          'source': 'product',
          'productId': productId,
          'buyerId': buyerId,
          'sellerId': sellerId,
          'chatId': chatId,
          'itemName': selected['itemName'],
          'price': selected['price'],
          'imagePaths': selected['imagePaths'] ?? <String>[],
          'status': 'Settled',
          if (!ordinaryOrderSnapshot.exists) 'createdAt': now,
          'updatedAt': now,
        }, SetOptions(merge: true));
        transaction.set(ordinarySaleRef, {
          'saleId': 'product_$productId',
          'source': 'product',
          'productId': productId,
          'orderId': 'product_$productId',
          'buyerId': buyerId,
          'sellerId': sellerId,
          'chatId': chatId,
          'itemName': selected['itemName'],
          'price': selected['price'],
          'imagePaths': selected['imagePaths'] ?? <String>[],
          'status': 'Settled',
          'soldAt': now,
          'createdAt': now,
        });
      }

      transaction.update(chatRef, {
        'offerItems': items,
        'settlementBuyerConfirmed': false,
        'settlementSellerConfirmed': false,
        'updatedAt': FieldValue.serverTimestamp(),
        'lastMessage': 'تم بيع قطعة واحدة',
      });
    });
  }

  Future<void> finalizeSettlement({required String chatId}) async {
    final user = _auth.currentUser;
    if (user == null) throw StateError('User must be signed in.');
    if (chatId.isEmpty) throw ArgumentError('Chat ID is required.');

    final chatRef = CompanyFirebase.collection('chats').doc(chatId);
    await _firestore.runTransaction((transaction) async {
      final chatSnapshot = await transaction.get(chatRef);
      if (!chatSnapshot.exists) throw StateError('Chat not found.');

      final data = chatSnapshot.data()!;
      final buyerId = data['buyerId'] as String? ?? '';
      final sellerId = data['sellerId'] as String? ?? '';
      if (user.uid != sellerId) {
        throw StateError('Only the seller can finalize the sale.');
      }
      if (buyerId.isEmpty ||
          data['settlementBuyerConfirmed'] != true ||
          data['settlementSellerConfirmed'] != true) {
        throw StateError('Both parties must confirm before finalization.');
      }

      final chatType = _chatTypeOf({...data, 'id': chatId});
      if (chatType == 'direct' || chatType == 'legacy') {
        throw StateError('Settlement is unavailable for this conversation type.');
      }
      final expectedSource = chatType == 'offers' ? 'offer' : 'product';

      final rawItems = data['offerItems'];
      final items = rawItems is List
          ? rawItems.whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item)).toList()
          : <Map<String, dynamic>>[];
      final activeItems = items.where((item) =>
          item['source'] == expectedSource && item['status'] == 'Reserved').toList();
      if (activeItems.isEmpty) {
        throw StateError('There are no active reserved items in this account.');
      }

      final sourceRefs = <DocumentReference<Map<String, dynamic>>>[];
      final offerRefs = <DocumentReference<Map<String, dynamic>>?>[];
      final reservationRefs = <DocumentReference<Map<String, dynamic>>?>[];
      final orderRefs = <DocumentReference<Map<String, dynamic>>?>[];
      final orderEventRefs = <DocumentReference<Map<String, dynamic>>?>[];
      final eventRefs = <DocumentReference<Map<String, dynamic>>?>[];
      final saleRefs = <DocumentReference<Map<String, dynamic>>?>[];
      for (final item in activeItems) {
        final itemId = item['itemId'] as String? ?? '';
        if (itemId.isEmpty || item['reservedBy'] != buyerId) {
          throw StateError('Invalid reserved item in this account.');
        }
        if (expectedSource == 'offer') {
          final offerId = item['offerId'] as String? ?? '';
          if (offerId.isEmpty) throw StateError('Offer item information is incomplete.');
          final offerRef = CompanyFirebase.collection('offers').doc(offerId);
          final offerItemRef = offerRef.collection('items').doc(itemId);
          offerRefs.add(offerRef);
          sourceRefs.add(offerItemRef);
          reservationRefs.add(offerItemRef.collection('reservations').doc(buyerId));
          final offerOrderRef =
              chatRef.collection('orders').doc('offer_${offerId}_${itemId}');
          orderRefs.add(offerOrderRef);
          orderEventRefs.add(offerOrderRef.collection('events').doc());
          eventRefs.add(null);
          saleRefs.add(chatRef.collection('sales').doc('offer_${offerId}_${itemId}'));
        } else {
          final productId = item['productId'] as String? ?? itemId;
          final productRef = CompanyFirebase.collection('products').doc(productId);
          final reservationRef = productRef.collection('reservations').doc(buyerId);
          offerRefs.add(null);
          sourceRefs.add(productRef);
          reservationRefs.add(reservationRef);
          orderRefs.add(chatRef.collection('orders').doc('product_$productId'));
          orderEventRefs.add(null);
          eventRefs.add(reservationRef.collection('events').doc());
          saleRefs.add(chatRef.collection('sales').doc('product_$productId'));
        }
      }

      // Complete every read before writing, as required by Firestore transactions.
      final offerSnapshots = <DocumentSnapshot<Map<String, dynamic>>?>[];
      final sourceSnapshots = <DocumentSnapshot<Map<String, dynamic>>>[];
      final reservationSnapshots = <DocumentSnapshot<Map<String, dynamic>>?>[];
      final orderSnapshots = <DocumentSnapshot<Map<String, dynamic>>?>[];
      final saleSnapshots = <DocumentSnapshot<Map<String, dynamic>>?>[];
      for (final offerRef in offerRefs) {
        offerSnapshots.add(offerRef == null ? null : await transaction.get(offerRef));
      }
      for (final sourceRef in sourceRefs) {
        sourceSnapshots.add(await transaction.get(sourceRef));
      }
      for (final reservationRef in reservationRefs) {
        reservationSnapshots.add(
          reservationRef == null ? null : await transaction.get(reservationRef),
        );
      }
      for (final orderRef in orderRefs) {
        orderSnapshots.add(
          orderRef == null ? null : await transaction.get(orderRef),
        );
      }
      for (final saleRef in saleRefs) {
        saleSnapshots.add(
          saleRef == null ? null : await transaction.get(saleRef),
        );
      }

      for (var i = 0; i < activeItems.length; i++) {
        final sourceSnapshot = sourceSnapshots[i];
        if (!sourceSnapshot.exists) {
          throw StateError('A reserved item no longer exists.');
        }
        final sourceData = sourceSnapshot.data()!;
        if (sourceData['status'] != 'Reserved' ||
            (sourceData['reservedBy'] ?? sourceData['buyerId']) != buyerId) {
          throw StateError('A reservation is no longer active.');
        }
        if (expectedSource == 'offer') {
          final offerSnapshot = offerSnapshots[i];
          if (offerSnapshot == null ||
              !offerSnapshot.exists ||
              offerSnapshot.data()?['sellerId'] != sellerId) {
            throw StateError('An offer does not belong to the chat seller.');
          }
        } else if (sourceData['sellerId'] != sellerId) {
          throw StateError('A product does not belong to the chat seller.');
        }
        if (!_matchesAuthoritativeItemDetails(activeItems[i], sourceData)) {
          throw StateError('A reserved item price or name changed. Refresh the reservation before settlement.');
        }
        final reservationSnapshot = reservationSnapshots[i];
        if (expectedSource == 'offer') {
          final reservationData = reservationSnapshot?.data();
          if (reservationSnapshot == null ||
              !reservationSnapshot.exists ||
              reservationData?['status'] != 'Active' ||
              reservationData?['userId'] != buyerId) {
            throw StateError('An offer reservation is no longer active.');
          }
          if (saleSnapshots[i]?.exists == true) {
            throw StateError('A sale record already exists for an offer reservation.');
          }
          final orderSnapshot = orderSnapshots[i];
          if (orderSnapshot?.exists == true) {
            final order = orderSnapshot!.data() ?? {};
            if (order['source'] != 'offer' ||
                order['offerId'] != activeItems[i]['offerId'] ||
                order['itemId'] != activeItems[i]['itemId'] ||
                order['buyerId'] != buyerId ||
                order['sellerId'] != sellerId ||
                order['chatId'] != chatId ||
                order['status'] != 'Reserved') {
              throw StateError('A normalized offer order is no longer active.');
            }
          }
        } else {
          final orderSnapshot = orderSnapshots[i];
          final ledgerExists = reservationSnapshot?.exists == true;
          final orderExists = orderSnapshot?.exists == true;
          if (saleSnapshots[i]?.exists == true) {
            throw StateError('A sale record already exists for an active reservation.');
          }
          if (ledgerExists != orderExists) {
            throw StateError('The reservation ledger and normalized order are inconsistent.');
          }
          if (ledgerExists &&
              (reservationSnapshot?.data()?['status'] != 'Active' ||
                  reservationSnapshot?.data()?['buyerId'] != buyerId ||
                  reservationSnapshot?.data()?['sellerId'] != sellerId ||
                  reservationSnapshot?.data()?['productId'] !=
                      (activeItems[i]['productId'] as String? ?? activeItems[i]['itemId']) ||
                  reservationSnapshot?.data()?['chatId'] != chatId ||
                  orderSnapshot?.data()?['status'] != 'Reserved')) {
            throw StateError('An ordinary reservation is no longer active.');
          }
        }
      }

      for (final item in activeItems) {
        item['status'] = 'Settled';
        item['soldTo'] = buyerId;
        item['soldAt'] = Timestamp.now();
      }

      for (var i = 0; i < activeItems.length; i++) {
        final now = FieldValue.serverTimestamp();
        transaction.update(sourceRefs[i], {
          'status': 'Sold',
          'soldTo': buyerId,
          'soldAt': now,
        });
        final reservationRef = reservationRefs[i];
        if (expectedSource == 'offer') {
          transaction.update(reservationRef!, {
            'status': 'Settled',
            'settledAt': now,
          });
          final item = activeItems[i];
          final offerId = item['offerId'] as String;
          final itemId = item['itemId'] as String;
          final offerOrderRef = orderRefs[i]!;
          final offerOrderSnapshot = orderSnapshots[i];
          final sourceData = sourceSnapshots[i].data()!;
          if (offerOrderSnapshot?.exists == true) {
            transaction.update(offerOrderRef, {
              'status': 'Settled',
              'updatedAt': now,
            });
          } else {
            transaction.set(offerOrderRef, {
              'orderId': 'offer_${offerId}_${itemId}',
              'source': 'offer',
              'offerId': offerId,
              'itemId': itemId,
              'buyerId': buyerId,
              'sellerId': sellerId,
              'chatId': chatId,
              'itemName': sourceData['name'],
              'price': sourceData['price'],
              'imagePaths': sourceData['imagePaths'] ?? <String>[],
              'status': 'Settled',
              'createdAt': now,
              'updatedAt': now,
            });
          }
          transaction.set(orderEventRefs[i]!, {
            'type': 'settled',
            'orderId': 'offer_${offerId}_${itemId}',
            'source': 'offer',
            'offerId': offerId,
            'itemId': itemId,
            'buyerId': buyerId,
            'sellerId': sellerId,
            'chatId': chatId,
            'status': 'Settled',
            'actorId': user.uid,
            'actorRole': 'seller',
            'occurredAt': now,
          });
          transaction.set(saleRefs[i]!, {
            'saleId': 'offer_${offerId}_${itemId}',
            'source': 'offer',
            'offerId': offerId,
            'itemId': itemId,
            'buyerId': buyerId,
            'sellerId': sellerId,
            'chatId': chatId,
            'itemName': item['itemName'],
            'price': item['price'],
            'imagePaths': sourceData['imagePaths'] ?? <String>[],
            'status': 'Settled',
            'soldAt': now,
            'createdAt': now,
          });
        } else {
          final ledgerExists = reservationSnapshots[i]?.exists == true;
          final productId =
              activeItems[i]['productId'] as String? ?? activeItems[i]['itemId'] as String;
          transaction.set(reservationRef!, {
            'productId': productId,
            'buyerId': buyerId,
            'sellerId': sellerId,
            'chatId': chatId,
            'status': 'Settled',
            if (!ledgerExists) 'createdAt': now,
            'updatedAt': now,
          }, SetOptions(merge: true));
          transaction.set(eventRefs[i]!, {
            'type': ledgerExists ? 'settled' : 'legacy_settled',
            'status': 'Settled',
            'productId': productId,
            'buyerId': buyerId,
            'sellerId': sellerId,
            'actorId': user.uid,
            'actorRole': 'seller',
            'occurredAt': now,
          });
          transaction.set(orderRefs[i]!, {
            'orderId': 'product_$productId',
            'source': 'product',
            'productId': productId,
            'buyerId': buyerId,
            'sellerId': sellerId,
            'chatId': chatId,
            'itemName': activeItems[i]['itemName'],
            'price': activeItems[i]['price'],
            'imagePaths': activeItems[i]['imagePaths'] ?? <String>[],
            'status': 'Settled',
            if (orderSnapshots[i]?.exists != true) 'createdAt': now,
            'updatedAt': now,
          }, SetOptions(merge: true));
          transaction.set(saleRefs[i]!, {
            'saleId': 'product_$productId',
            'source': 'product',
            'productId': productId,
            'orderId': 'product_$productId',
            'buyerId': buyerId,
            'sellerId': sellerId,
            'chatId': chatId,
            'itemName': activeItems[i]['itemName'],
            'price': activeItems[i]['price'],
            'imagePaths': activeItems[i]['imagePaths'] ?? <String>[],
            'status': 'Settled',
            'soldAt': now,
            'createdAt': now,
          });
        }
      }

      transaction.update(chatRef, {
        'offerItems': items,
        'settlementBuyerConfirmed': false,
        'settlementSellerConfirmed': false,
        'updatedAt': FieldValue.serverTimestamp(),
        'lastMessage': 'تم إتمام تسوية الحساب',
      });
    });
  }

  Future<String> getOrCreateOfferChat({
    required String offerId,
    required String itemId,
    required String itemName,
    required List<String> imagePaths,
    required String buyerId,
    required String sellerId,
    required String price,
  }) async {
    final user = _auth.currentUser;
    if (user == null) throw StateError('User must be signed in.');
    if (offerId.isEmpty ||
        itemId.isEmpty ||
        buyerId.isEmpty ||
        sellerId.isEmpty) {
      throw ArgumentError('Offer, item, buyer, and seller IDs are required.');
    }
    if (buyerId == sellerId) {
      throw StateError('Buyer and seller must be different.');
    }
    if (user.uid != sellerId) {
      throw StateError('Only the seller can open this offer chat.');
    }

    final chatId = _resolveTypedChatId(
      buyerId: buyerId,
      sellerId: sellerId,
      chatType: 'offers',
    );
    final ref = CompanyFirebase.collection('chats').doc(chatId);
    final saleRef = ref.collection('sales').doc('offer_${offerId}_${itemId}');

    final item = <String, dynamic>{
      'source': 'offer',
      'offerId': offerId,
      'itemId': itemId,
      'itemName': itemName,
      'price': price,
      'imagePaths': imagePaths,
      'reservedBy': buyerId,
      'status': 'Reserved',
    };

    var newlyAdded = false;

    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(ref);
      final saleSnapshot = await transaction.get(saleRef);
      if (saleSnapshot.exists) return;

      if (!snapshot.exists) {
        transaction.set(ref, {
          'productId': 'combined_$chatId',
          'productName': 'حساب مشتريات العروض',
          'chatType': 'offers',
          'buyerId': buyerId,
          'sellerId': sellerId,
          'participants': [buyerId, sellerId],
          'offerItems': [item],
          'settlementBuyerConfirmed': false,
          'settlementSellerConfirmed': false,
          'settledOrders': [],
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
          'lastMessage': 'تم حجز $itemName',
        });
        newlyAdded = true;
        return;
      }

      final data = snapshot.data()!;
      final rawParticipants = data['participants'];
      if ((data['chatType'] != null && data['chatType'] != 'offers') ||
          data['buyerId'] != buyerId ||
          data['sellerId'] != sellerId ||
          rawParticipants is! List ||
          !rawParticipants.contains(buyerId) ||
          !rawParticipants.contains(sellerId)) {
        throw StateError('Chat participants do not match.');
      }

      final rawItems = data['offerItems'];
      final items = rawItems is List
          ? rawItems
                .whereType<Map>()
                .map((value) => Map<String, dynamic>.from(value))
                .toList()
          : <Map<String, dynamic>>[];

      final index = items.indexWhere(
        (value) => value['offerId'] == offerId && value['itemId'] == itemId,
      );

      if (index < 0) {
        items.add(item);
        newlyAdded = true;
      } else {
        // Keep settled items out of the active total when opening the chat.
        final previousStatus = items[index]['status'];

        items[index] = {
          ...items[index],
          ...item,
          if (previousStatus == 'Settled') 'status': 'Settled',
        };

        // A cancelled item can be reactivated only when the manager
        // passes it again as an actually reserved offer item.
        if (previousStatus == 'Cancelled') {
          newlyAdded = true;
        }
      }

      final updates = <String, dynamic>{
        'offerItems': items,
        'updatedAt': FieldValue.serverTimestamp(),
      };

      if (newlyAdded) {
        updates['settlementBuyerConfirmed'] = false;
        updates['settlementSellerConfirmed'] = false;
        updates['lastMessage'] = 'تم حجز $itemName';
      }

      transaction.update(ref, updates);
    });

    if (newlyAdded) {
      await _notifySafely(
        userId: buyerId,
        title: 'محادثة العرض',
        message: 'تم تحديث تفاصيل القطعة: $itemName.',
        productId: 'offer_$offerId',
        chatId: chatId,
      );
    }

    return chatId;
  }

  /// Reconciles copied reservation snapshots against their source records.
  /// Deleted/cancelled items are hidden from the active order total; messages
  /// and settled-order history are deliberately left untouched.
  Future<void> reconcileChatItems(String chatId) async {
    final user = _auth.currentUser;
    if (user == null || chatId.isEmpty) return;

    final chatRef = CompanyFirebase.collection('chats').doc(chatId);
    try {
      final initial = await chatRef.get();
      if (!initial.exists) return;
      final initialData = initial.data() ?? {};
      final buyerId = initialData['buyerId'] as String? ?? '';
      final sellerId = initialData['sellerId'] as String? ?? '';
      if (user.uid != buyerId && user.uid != sellerId) return;

      await _firestore.runTransaction((transaction) async {
        final chatSnapshot = await transaction.get(chatRef);
        if (!chatSnapshot.exists) return;
        final chat = chatSnapshot.data() ?? {};
        final rawItems = chat['offerItems'];
        if (rawItems is! List) return;

        final items = rawItems
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList();
        final currentBuyerId = chat['buyerId'] as String? ?? '';
        if (currentBuyerId.isEmpty) return;

        final offerRefs = <String, DocumentReference<Map<String, dynamic>>>{};
        final offerItemRefs = <String, DocumentReference<Map<String, dynamic>>>{};
        final reservationRefs = <String, DocumentReference<Map<String, dynamic>>>{};
        final offerOrderRefs = <String, DocumentReference<Map<String, dynamic>>>{};
        final offerSaleRefs = <String, DocumentReference<Map<String, dynamic>>>{};
        final productRefs = <String, DocumentReference<Map<String, dynamic>>>{};
        final productReservationRefs =
            <String, DocumentReference<Map<String, dynamic>>>{};
        final productOrderRefs =
            <String, DocumentReference<Map<String, dynamic>>>{};
        final productSaleRefs =
            <String, DocumentReference<Map<String, dynamic>>>{};

        for (final item in items.where((item) =>
            item['status'] == 'Reserved' || item['status'] == 'Settled')) {
          final source = item['source'] as String? ??
              (item['offerId'] != null ? 'offer' :
               item['productId'] != null ? 'product' : '');
          final itemId = item['itemId'] as String? ?? '';
          if (source == 'offer') {
            final offerId = item['offerId'] as String? ?? '';
            if (offerId.isEmpty || itemId.isEmpty) continue;
            offerRefs[offerId] = CompanyFirebase.collection('offers').doc(offerId);
            final itemRef = CompanyFirebase.collection('offers').doc(offerId)
                .collection('items').doc(itemId);
            offerItemRefs['$offerId::$itemId'] = itemRef;
            reservationRefs['$offerId::$itemId'] =
                itemRef.collection('reservations').doc(currentBuyerId);
            offerOrderRefs['$offerId::$itemId'] = chatRef.collection('orders')
                .doc('offer_${offerId}_${itemId}');
            offerSaleRefs['$offerId::$itemId'] = chatRef.collection('sales')
                .doc('offer_${offerId}_${itemId}');
          } else if (source == 'product') {
            final productId = item['productId'] as String? ?? itemId;
            if (productId.isNotEmpty) {
              final productRef =
                  CompanyFirebase.collection('products').doc(productId);
              productRefs[productId] = productRef;
              productReservationRefs[productId] =
                  productRef.collection('reservations').doc(currentBuyerId);
              productOrderRefs[productId] =
                  chatRef.collection('orders').doc('product_$productId');
              productSaleRefs[productId] =
                  chatRef.collection('sales').doc('product_$productId');
            }
          }
        }

        final offerSnapshots = <String, DocumentSnapshot<Map<String, dynamic>>>{};
        final itemSnapshots = <String, DocumentSnapshot<Map<String, dynamic>>>{};
        final reservationSnapshots = <String, DocumentSnapshot<Map<String, dynamic>>>{};
        final offerOrderSnapshots = <String, DocumentSnapshot<Map<String, dynamic>>>{};
        final offerSaleSnapshots = <String, DocumentSnapshot<Map<String, dynamic>>>{};
        final productSnapshots = <String, DocumentSnapshot<Map<String, dynamic>>>{};
        final productReservationSnapshots =
            <String, DocumentSnapshot<Map<String, dynamic>>>{};
        final productOrderSnapshots =
            <String, DocumentSnapshot<Map<String, dynamic>>>{};
        final productSaleSnapshots =
            <String, DocumentSnapshot<Map<String, dynamic>>>{};

        for (final entry in offerRefs.entries) {
          offerSnapshots[entry.key] = await transaction.get(entry.value);
        }
        for (final entry in offerItemRefs.entries) {
          itemSnapshots[entry.key] = await transaction.get(entry.value);
        }
        for (final entry in reservationRefs.entries) {
          reservationSnapshots[entry.key] = await transaction.get(entry.value);
        }
        for (final entry in offerOrderRefs.entries) {
          offerOrderSnapshots[entry.key] = await transaction.get(entry.value);
        }
        for (final entry in offerSaleRefs.entries) {
          offerSaleSnapshots[entry.key] = await transaction.get(entry.value);
        }
        for (final entry in productRefs.entries) {
          productSnapshots[entry.key] = await transaction.get(entry.value);
        }
        for (final entry in productReservationRefs.entries) {
          productReservationSnapshots[entry.key] =
              await transaction.get(entry.value);
        }
        for (final entry in productOrderRefs.entries) {
          productOrderSnapshots[entry.key] = await transaction.get(entry.value);
        }
        for (final entry in productSaleRefs.entries) {
          productSaleSnapshots[entry.key] = await transaction.get(entry.value);
        }

        var changed = false;

        void preserveSoldItem(Map<String, dynamic> item) {
          item['status'] = 'Settled';
          changed = true;
        }

        for (final item in items) {
          final wasSettled = item['status'] == 'Settled';
          if (item['status'] != 'Reserved' && !wasSettled) continue;
          final source = item['source'] as String? ??
              (item['offerId'] != null ? 'offer' :
               item['productId'] != null ? 'product' : '');
          final itemId = item['itemId'] as String? ?? '';
          if (source.isNotEmpty) item['source'] = source;

          if (source == 'offer') {
            final offerId = item['offerId'] as String? ?? '';
            final key = '$offerId::$itemId';
            final offerData = offerSnapshots[offerId]?.data();
            final sourceData = itemSnapshots[key]?.data();
            final reservationData = reservationSnapshots[key]?.data();
            final orderSnapshot = offerOrderSnapshots[key];
            final orderData = orderSnapshot?.data();
            final saleSnapshot = offerSaleSnapshots[key];
            final saleData = saleSnapshot?.data();
            final offerSellerId = offerData?['sellerId'];
            final hasConsistentOfferOrder =
                orderSnapshot?.exists == true &&
                orderData?['orderId'] == 'offer_${offerId}_${itemId}' &&
                orderData?['source'] == 'offer' &&
                orderData?['offerId'] == offerId &&
                orderData?['itemId'] == itemId &&
                orderData?['chatId'] == chatId &&
                orderData?['buyerId'] == currentBuyerId &&
                orderData?['sellerId'] == offerSellerId &&
                orderData?['itemName'] == sourceData?['name'] &&
                orderData?['price'] == sourceData?['price'];
            final isSettledForBuyer = sourceData?['status'] == 'Sold' &&
                sourceData?['soldTo'] == currentBuyerId &&
                reservationData?['status'] == 'Settled' &&
                reservationData?['userId'] == currentBuyerId &&
                reservationData?['offerId'] == offerId &&
                reservationData?['itemId'] == itemId &&
                hasConsistentOfferOrder &&
                orderData?['status'] == 'Settled' &&
                saleSnapshot?.exists == true &&
                saleData?['saleId'] == 'offer_${offerId}_${itemId}' &&
                saleData?['source'] == 'offer' &&
                saleData?['offerId'] == offerId &&
                saleData?['itemId'] == itemId &&
                saleData?['buyerId'] == currentBuyerId &&
                saleData?['sellerId'] == offerSellerId &&
                saleData?['chatId'] == chatId &&
                saleData?['itemName'] == sourceData?['name'] &&
                saleData?['price'] == sourceData?['price'] &&
                saleData?['status'] == 'Settled';
            if (isSettledForBuyer) {
              preserveSoldItem(item);
              continue;
            }
            final isActive = offerData != null &&
                offerData['isDeleted'] != true &&
                sourceData != null &&
                sourceData['status'] == 'Reserved' &&
                sourceData['reservedBy'] == currentBuyerId &&
                reservationData != null &&
                reservationData['userId'] == currentBuyerId &&
                reservationData['offerId'] == offerId &&
                reservationData['itemId'] == itemId &&
                reservationData['status'] == 'Active' &&
                hasConsistentOfferOrder &&
                orderData?['status'] == 'Reserved' &&
                saleSnapshot?.exists != true;
            if (!isActive || wasSettled) {
              final isConfirmedCancellation =
                  sourceData?['status'] == 'Available' &&
                  (sourceData?['reservedBy'] == null ||
                      sourceData?['reservedBy'] == '') &&
                  reservationData?['status'] == 'Cancelled' &&
                  hasConsistentOfferOrder &&
                  orderData?['status'] == 'Cancelled' &&
                  saleSnapshot?.exists != true;
              item['status'] =
                  isConfirmedCancellation ? 'Cancelled' : 'NeedsReview';
              changed = true;
            }
          } else if (source == 'product') {
            final productId = item['productId'] as String? ?? itemId;
            final sourceData = productSnapshots[productId]?.data();
            final reservationSnapshot =
                productReservationSnapshots[productId];
            final orderSnapshot = productOrderSnapshots[productId];
            final reservationData = reservationSnapshot?.data();
            final orderData = orderSnapshot?.data();
            final saleSnapshot = productSaleSnapshots[productId];
            final saleData = saleSnapshot?.data();
            final sellerId = sourceData?['sellerId'];
            final hasConsistentLedgerAndOrder =
                reservationSnapshot?.exists == true &&
                orderSnapshot?.exists == true &&
                reservationData?['productId'] == productId &&
                reservationData?['buyerId'] == currentBuyerId &&
                reservationData?['sellerId'] == sellerId &&
                reservationData?['chatId'] == chatId &&
                orderData?['source'] == 'product' &&
                orderData?['chatId'] == chatId &&
                orderData?['orderId'] == 'product_$productId' &&
                orderData?['productId'] == productId &&
                orderData?['buyerId'] == currentBuyerId &&
                orderData?['sellerId'] == sellerId &&
                orderData?['itemName'] == sourceData?['name'] &&
                orderData?['price'] == sourceData?['price'];
            final isSettledForBuyer = sourceData?['status'] == 'Sold' &&
                sourceData?['soldTo'] == currentBuyerId &&
                reservationData?['status'] == 'Settled' &&
                reservationData?['productId'] == productId &&
                reservationData?['buyerId'] == currentBuyerId &&
                reservationData?['sellerId'] == sellerId &&
                reservationData?['chatId'] == chatId &&
                orderData?['source'] == 'product' &&
                orderData?['chatId'] == chatId &&
                orderData?['productId'] == productId &&
                orderData?['buyerId'] == currentBuyerId &&
                orderData?['sellerId'] == sellerId &&
                orderData?['status'] == 'Settled' &&
                saleSnapshot?.exists == true &&
                saleData?['saleId'] == 'product_$productId' &&
                saleData?['source'] == 'product' &&
                saleData?['productId'] == productId &&
                saleData?['orderId'] == 'product_$productId' &&
                saleData?['buyerId'] == currentBuyerId &&
                saleData?['sellerId'] == sellerId &&
                saleData?['chatId'] == chatId &&
                saleData?['itemName'] == sourceData?['name'] &&
                saleData?['price'] == sourceData?['price'] &&
                saleData?['status'] == 'Settled';
            if (isSettledForBuyer) {
              preserveSoldItem(item);
              continue;
            }
            final isActive = sourceData != null &&
                sourceData['status'] == 'Reserved' &&
                sourceData['reservedBy'] == currentBuyerId &&
                hasConsistentLedgerAndOrder &&
                reservationData?['status'] == 'Active' &&
                orderData?['status'] == 'Reserved' &&
                saleSnapshot?.exists != true;
            if (!isActive || wasSettled) {
              final isConfirmedCancellation =
                  sourceData?['status'] == 'Available' &&
                  (sourceData?['reservedBy'] == null ||
                      sourceData?['reservedBy'] == '') &&
                  reservationData?['status'] == 'Cancelled' &&
                  orderData?['status'] == 'Cancelled' &&
                  saleSnapshot?.exists != true;
              // Legacy or contradictory records are quarantined, never
              // silently converted into a valid active/cancelled reservation.
              item['status'] =
                  isConfirmedCancellation ? 'Cancelled' : 'NeedsReview';
              changed = true;
            }
          }
        }

        if (changed) {
          transaction.update(chatRef, {
            'offerItems': items,
            'updatedAt': FieldValue.serverTimestamp(),
          });
        }
      });
    } catch (error, stackTrace) {
      debugPrint('T-SHIRT ART CHAT ITEM RECONCILIATION ERROR: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  Future<void> markMessagesDelivered({
    required String chatId,
    required List<Map<String, dynamic>> messages,
  }) async {
    final user = _auth.currentUser;
    if (user == null || chatId.isEmpty || messages.isEmpty) return;

    final pending = messages.where((message) {
      return message['senderId'] != user.uid &&
          message['deliveredAt'] == null &&
          (message['id'] as String? ?? '').isNotEmpty;
    }).take(400).toList();
    if (pending.isEmpty) return;

    final batch = _firestore.batch();
    for (final message in pending) {
      batch.update(_messagesCollection(chatId).doc(message['id'] as String), {
        'deliveredAt': FieldValue.serverTimestamp(),
      });
    }
    await batch.commit();
  }

  Future<void> markMessagesRead({
    required String chatId,
    required List<Map<String, dynamic>> messages,
  }) async {
    final user = _auth.currentUser;
    if (user == null || chatId.isEmpty || messages.isEmpty) return;
    final batch = _firestore.batch();
    var writes = 0;
    for (final message in messages) {
      if (message['senderId'] == user.uid || message['readAt'] != null) {
        continue;
      }
      final id = message['id'] as String? ?? '';
      if (id.isEmpty) continue;
      batch.update(_messagesCollection(chatId).doc(id), {
        'deliveredAt': message['deliveredAt'] ?? FieldValue.serverTimestamp(),
        'readAt': FieldValue.serverTimestamp(),
      });
      writes++;
      if (writes >= 400) break;
    }
    if (writes > 0) await batch.commit();
  }

  Stream<Map<String, dynamic>?> watchChat(String chatId) {
    if (chatId.isEmpty) {
      return Stream.value(null);
    }

    return CompanyFirebase.collection('chats')
        .doc(chatId)
        .snapshots()
        .map((snapshot) => snapshot.exists ? snapshot.data() : null);
  }

  /// Streams the authoritative normalized order projection for a chat.
  /// Legacy chat arrays remain a UI fallback until old records are backfilled.
  Stream<List<Map<String, dynamic>>> watchChatOrders(String chatId) {
    if (chatId.isEmpty) return Stream.value(const []);
    return CompanyFirebase.collection('chats')
        .doc(chatId)
        .collection('orders')
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map((document) => {
                    'id': document.id,
                    ...document.data(),
                  })
              .toList(),
        );
  }

  /// Streams immutable sale snapshots independently of the legacy
  /// settledOrders compatibility array.
  Stream<List<Map<String, dynamic>>> watchChatSales(String chatId) {
    if (chatId.isEmpty) return Stream.value(const []);
    return CompanyFirebase.collection('chats')
        .doc(chatId)
        .collection('sales')
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map((document) => {
                    'id': document.id,
                    ...document.data(),
                  })
              .toList(),
        );
  }

  Future<void> sendMessage({
    required String chatId,
    required String text,
  }) async {
    final user = _auth.currentUser;

    if (user == null) {
      throw StateError('User must be signed in.');
    }

    final message = text.trim();

    if (chatId.isEmpty || message.isEmpty) {
      return;
    }

    final chatReference = CompanyFirebase.collection('chats').doc(chatId);
    // Firestore rules validate membership on the batch itself, avoiding a
    // separate network read before the message is committed.
    final messageReference = _messagesCollection(chatId).doc();
    final batch = _firestore.batch();
    batch.set(messageReference, {
      'senderId': user.uid,
      'text': message,
      'createdAt': FieldValue.serverTimestamp(),
    });
    batch.update(chatReference, {
      'lastMessage': message,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    await batch.commit();

    _dispatchMessageNotificationsFromChat(
      chatId: chatId,
      senderId: user.uid,
      messageId: messageReference.id,
      title: 'رسالة جديدة',
      message: message,
    );
  }

  Future<void> sendMediaMessage({
    required String chatId,
    required String mediaUrl,
    required String mediaType,
    String caption = '',
  }) async {
    final user = _auth.currentUser;
    if (user == null) throw StateError('User must be signed in.');
    if (chatId.isEmpty || mediaUrl.trim().isEmpty) {
      throw StateError('Chat ID and media URL are required.');
    }
    if (mediaType != 'image' && mediaType != 'video' && mediaType != 'audio') {
      throw ArgumentError.value(mediaType, 'mediaType');
    }

    final chatRef = CompanyFirebase.collection('chats').doc(chatId);
    // Membership is checked by Firestore security rules on this atomic batch.
    final trimmedCaption = caption.trim();
    final label = mediaType == 'image'
        ? '📷 صورة'
        : mediaType == 'video'
        ? '🎥 فيديو'
        : '🎙️ رسالة صوتية';
    final lastMessage = trimmedCaption.isEmpty
        ? label
        : '$label: $trimmedCaption';

    final messageReference = _messagesCollection(chatId).doc();
    final batch = _firestore.batch();
    batch.set(messageReference, {
      'senderId': user.uid,
      'text': trimmedCaption,
      'type': mediaType,
      'mediaUrl': mediaUrl,
      'createdAt': FieldValue.serverTimestamp(),
    });
    batch.update(chatRef, {
      'lastMessage': lastMessage,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    await batch.commit();

    _dispatchMessageNotificationsFromChat(
      chatId: chatId,
      senderId: user.uid,
      messageId: messageReference.id,
      title: 'رسالة جديدة',
      message: lastMessage,
    );
  }

  Future<void> deleteMessage({
    required String chatId,
    required String messageId,
  }) async {
    final user = _auth.currentUser;

    if (user == null || chatId.isEmpty || messageId.isEmpty) {
      return;
    }

    final messageReference = _messagesCollection(chatId).doc(messageId);

    final messageSnapshot = await messageReference.get();

    if (!messageSnapshot.exists) {
      return;
    }

    final messageData = messageSnapshot.data() ?? {};

    if (messageData['senderId'] != user.uid) {
      throw StateError('You can only delete your own messages.');
    }

    await messageReference.delete();

    final latestMessages = await _messagesCollection(chatId)
        .orderBy('createdAt', descending: true)
        .limit(1)
        .get();

    final latestMessage = latestMessages.docs.isEmpty
        ? null
        : latestMessages.docs.first.data();
    final latestText = latestMessage?['text'] as String? ?? '';
    final latestType = latestMessage?['type'] as String?;
    final latestPreview = switch (latestType) {
      'image' => latestText.isEmpty ? '📷 صورة' : '📷 صورة: $latestText',
      'video' => latestText.isEmpty ? '🎥 فيديو' : '🎥 فيديو: $latestText',
      'audio' => latestText.isEmpty ? '🎙️ رسالة صوتية' : '🎙️ رسالة صوتية: $latestText',
      _ => latestText,
    };

    await CompanyFirebase.collection('chats').doc(chatId).update({
      'lastMessage': latestPreview,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Stream<Map<String, dynamic>?> watchChatPartner(String chatId) {
    final user = _auth.currentUser;

    if (user == null || chatId.isEmpty) {
      return Stream.value(null);
    }

    return CompanyFirebase.collection('chats').doc(chatId).snapshots().asyncMap((
      chatSnapshot,
    ) async {
      if (!chatSnapshot.exists) {
        return null;
      }

      final data = chatSnapshot.data() ?? {};
      final participants = data['participants'];

      if (participants is! List) {
        return null;
      }

      final participantIds = participants.whereType<String>().toList();

      final otherUserId = participantIds.firstWhere(
        (id) => id != user.uid,
        orElse: () => '',
      );

      if (otherUserId.isEmpty) {
        return null;
      }

      final profileSnapshot = await CompanyFirebase.collection('seller_profiles')
          .doc(otherUserId)
          .get();

      if (!profileSnapshot.exists) {
        return {'id': otherUserId, 'name': '', 'photoUrl': ''};
      }

      final profile = profileSnapshot.data() ?? {};

      return {
        'id': otherUserId,
        'name': profile['name'] as String? ?? '',
        'photoUrl': profile['photoUrl'] as String? ?? '',
      };
    });
  }

  Stream<List<Map<String, dynamic>>> watchRecentMessages(String chatId) {
    final user = _auth.currentUser;
    if (chatId.isEmpty || user == null) {
      return Stream.value(const <Map<String, dynamic>>[]);
    }
    return _messagesCollection(chatId)
        .orderBy('createdAt', descending: true)
        .limit(50)
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((document) => {'id': document.id, ...document.data()})
            .toList());
  }

  Stream<List<Map<String, dynamic>>> watchMessages(
    String chatId, {
    int limit = 50,
  }) {
    final user = _auth.currentUser;
    if (chatId.isEmpty || user == null) {
      return Stream.value(const <Map<String, dynamic>>[]);
    }

    final chatReference = CompanyFirebase.collection('chats').doc(chatId);

    // Re-evaluate visible messages whenever either the chat cutoff or
    // the underlying message collection changes, without extra packages.
    return Stream<List<Map<String, dynamic>>>.multi((controller) {
      List<QueryDocumentSnapshot<Map<String, dynamic>>>? latestMessages;
      Map<String, dynamic>? latestChat;
      var closed = false;

      void emitVisibleMessages() {
        if (closed || latestMessages == null || latestChat == null) return;

        final clearedAtMap = latestChat!['clearedAt'];
        final cutoff = clearedAtMap is Map ? clearedAtMap[user.uid] : null;

        final visible = latestMessages!
            .where((document) {
              if (cutoff is! Timestamp) return true;
              final createdAt = document.data()['createdAt'];
              return createdAt is Timestamp && createdAt.compareTo(cutoff) > 0;
            })
            .map((document) => {'id': document.id, ...document.data()})
            .toList();

        controller.add(visible);
      }

      final chatSubscription = chatReference.snapshots().listen((snapshot) {
        latestChat = snapshot.data() ?? <String, dynamic>{};
        emitVisibleMessages();
      }, onError: controller.addError);

      final messagesSubscription = _messagesCollection(chatId)
          .orderBy('createdAt', descending: true)
          .limit(limit < 1 ? 50 : limit)
          .snapshots()
          .listen((snapshot) {
            // Keep only a bounded live window. Reverse it for the existing
            // oldest-first chat UI; the page grows this window on demand.
            latestMessages = snapshot.docs.reversed.toList(growable: false);
            emitVisibleMessages();
          }, onError: controller.addError);

      controller.onCancel = () {
        closed = true;
        chatSubscription.cancel();
        messagesSubscription.cancel();
      };
    });
  }

  Stream<List<Map<String, dynamic>>> watchMyChats() {
    final user = _auth.currentUser;

    if (user == null) {
      return Stream.value(const <Map<String, dynamic>>[]);
    }

    return CompanyFirebase.collection('chats')
        .where('participants', arrayContains: user.uid)
        .orderBy('updatedAt', descending: true)
        .snapshots()
        .map((snapshot) {
          final visibleChats = snapshot.docs
              .map((document) => {'id': document.id, ...document.data()})
              .where((chat) {
                final clearedAtMap = chat['clearedAt'];
                final cutoff = clearedAtMap is Map
                    ? clearedAtMap[user.uid]
                    : null;
                final updatedAt = chat['updatedAt'];

                if (cutoff is! Timestamp || updatedAt is! Timestamp) {
                  return true;
                }
                return updatedAt.compareTo(cutoff) > 0;
              });

          // Older releases created one chat per product. Prefer the new
          // buyer/seller combined thread without deleting legacy messages.
          final chatsByPair = <String, Map<String, dynamic>>{};
          int rank(Map<String, dynamic> chat) {
            final productId = chat['productId'] as String? ?? '';
            if (productId.startsWith('combined_')) return 3;
            final id = chat['id'] as String? ?? '';
            if (id.startsWith('offer_')) return 2;
            return 1;
          }

          for (final chat in visibleChats) {
            final buyerId = chat['buyerId'] as String? ?? '';
            final sellerId = chat['sellerId'] as String? ?? '';
            if (buyerId.isEmpty || sellerId.isEmpty) {
              chatsByPair[chat['id'] as String? ?? ''] = chat;
              continue;
            }

            final key = '$buyerId::$sellerId::${_chatTypeOf(chat)}';
            final previous = chatsByPair[key];
            if (previous == null || rank(chat) > rank(previous)) {
              chatsByPair[key] = chat;
            } else if (rank(chat) == rank(previous)) {
              final currentTime = chat['updatedAt'];
              final previousTime = previous['updatedAt'];
              if (currentTime is Timestamp &&
                  previousTime is Timestamp &&
                  currentTime.compareTo(previousTime) > 0) {
                chatsByPair[key] = chat;
              }
            }
          }

          final result = chatsByPair.values.toList();
          result.sort((a, b) {
            final aTime = a['updatedAt'];
            final bTime = b['updatedAt'];
            if (aTime is Timestamp && bTime is Timestamp) {
              return bTime.compareTo(aTime);
            }
            return 0;
          });
          return result;
        });
  }

  Future<void> deleteChat(String chatId) async {
    final user = _auth.currentUser;
    if (user == null || chatId.isEmpty) {
      throw StateError('You must be signed in to clear a chat.');
    }

    final chatReference = CompanyFirebase.collection('chats').doc(chatId);
    final chatSnapshot = await chatReference.get();

    if (!chatSnapshot.exists) return;

    final chatData = chatSnapshot.data() ?? {};
    final participants = chatData['participants'];

    if (participants is! List || !participants.contains(user.uid)) {
      throw StateError('You are not a participant in this chat.');
    }

    // Clear history for this user only; keep shared messages and order data.
    await chatReference.update({
      'clearedAt.${user.uid}': FieldValue.serverTimestamp(),
    });
  }

  Future<void> markChatAsRead(String chatId) async {
    final user = _auth.currentUser;

    if (user == null || chatId.isEmpty) {
      return;
    }

    await CompanyFirebase.collection('chats').doc(chatId).update({
      'lastReadBy.${user.uid}': FieldValue.serverTimestamp(),
    });
  }
}
