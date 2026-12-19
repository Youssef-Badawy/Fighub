import 'company_firebase.dart';
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';

import 'cloudinary_service.dart';
import 'seller_profile_service.dart';
import 'one_signal_service.dart';

class AuthManager extends ChangeNotifier {
  static final AuthManager _instance = AuthManager._internal();

  factory AuthManager() => _instance;

  AuthManager._internal();

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore =
      CompanyFirebase.firestore;
  final CloudinaryService _cloudinaryService =
      CloudinaryService();
  final SellerProfileService _sellerProfileService =
      SellerProfileService();

  bool _isLoggedIn = false;
  String _name = '';
  String _email = '';
  String _phone = '';
  String _photoUrl = '';
  String _bio = '';
  String _coverUrl = '';
  List<String> _interests = [];

  bool get isLoggedIn => _isLoggedIn;
  String get name => _name;
  String get email => _email;
  String get phone => _phone;
  String get photoUrl => _photoUrl;
  String get bio => _bio;
  String get coverUrl => _coverUrl;
  bool get isGuest => _auth.currentUser?.isAnonymous ?? false;
  List<String> get interests => List.unmodifiable(_interests);

  void _syncPushIdentity(String userId) {
    if (userId.isEmpty || _auth.currentUser?.isAnonymous == true) return;
    unawaited(
      OneSignalService()
          .initialize(userId: userId)
          .catchError((Object error, StackTrace stackTrace) {
        debugPrint('T-Shirt Art push identity sync failed: $error');
      }),
    );
  }

  Future<void> load() async {
    final user = _auth.currentUser;

    if (user == null) {
      _isLoggedIn = false;
      _name = '';
      _email = '';
      _phone = '';
      _photoUrl = '';
      _bio = '';
      _coverUrl = '';
      _interests = [];
      notifyListeners();
      return;
    }

    _isLoggedIn = true;
    _syncPushIdentity(user.uid);
    _email = user.email ?? '';
    _phone = user.phoneNumber ?? '';
    _photoUrl = user.photoURL ?? '';

    try {
      final document = await _firestore
          .collection('users')
          .doc(user.uid)
          .get()
          .timeout(const Duration(seconds: 8));

      if (document.exists) {
        final data = document.data();

        _name = data?['name'] as String? ?? '';
        _phone =
            data?['phone'] as String? ?? _phone;
        final storedPhotoUrl = data?['photoUrl'] as String? ?? '';
        if (storedPhotoUrl.trim().isNotEmpty) {
          _photoUrl = storedPhotoUrl.trim();
        }
        _bio = data?['bio'] as String? ?? '';
        _coverUrl = (data?['coverUrl'] as String? ?? '').trim();

        final rawInterests = data?['interests'];

        _interests = rawInterests is List
            ? rawInterests.whereType<String>().toList()
            : [];
      } else {
        _name = user.displayName ?? '';
        _bio = '';
        _coverUrl = '';
        _interests = [];
        if (!user.isAnonymous) {
          await _firestore.collection('users').doc(user.uid).set({
            'name': _name,
            'email': _email,
            'phone': _phone,
            'photoUrl': _photoUrl,
            'role': 'user',
            'createdAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
        }
      }
    } catch (_) {
      _name = user.displayName ?? '';
      _bio = '';
      _coverUrl = '';
      _interests = [];
    }

    // Public seller-profile synchronization is secondary startup work. Do not
    // block entry to the app while waiting for this network operation.
    unawaited(
      _syncSellerProfile()
          .timeout(const Duration(seconds: 8))
          .catchError((Object error, StackTrace stackTrace) {
        debugPrint('Startup seller profile sync failed: $error');
      }),
    );

    notifyListeners();
  }

  Future<void> register({
    required String name,
    required String email,
    required String phone,
    required String password,
    List<String> interests = const [],
  }) async {
    final currentUser = _auth.currentUser;
    final credential = currentUser?.isAnonymous == true
        ? await currentUser!.linkWithCredential(
            EmailAuthProvider.credential(
              email: email,
              password: password,
            ),
          )
        : await _auth.createUserWithEmailAndPassword(
            email: email,
            password: password,
          );

    final user = credential.user;

    if (user == null) {
      throw FirebaseAuthException(
        code: 'user-not-created',
        message: 'Unable to create the account.',
      );
    }

    await user.updateDisplayName(name);

    await _firestore
        .collection('users')
        .doc(user.uid)
        .set({
      'name': name,
      'email': email,
      'phone': phone,
      'photoUrl': _photoUrl,
      'bio': _bio,
      'coverUrl': _coverUrl,
      'interests': interests,
      'role': 'user',
      'createdAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    _isLoggedIn = true;
    _syncPushIdentity(user.uid);
    _name = name;
    _email = email;
    _phone = phone;
    _interests = List<String>.from(interests);

    await _syncSellerProfile();

    notifyListeners();
  }

  Future<void> login({
    required String email,
    required String password,
  }) async {
    final credential =
        await _auth.signInWithEmailAndPassword(
      email: email,
      password: password,
    );

    final user = credential.user;

    if (user == null) {
      throw FirebaseAuthException(
        code: 'user-not-found',
        message: 'Unable to sign in.',
      );
    }

    _isLoggedIn = true;
    _syncPushIdentity(user.uid);
    _email = user.email ?? email;
    _phone = user.phoneNumber ?? '';
    _photoUrl = user.photoURL ?? '';

    final document = await _firestore
        .collection('users')
        .doc(user.uid)
        .get();

    if (document.exists) {
      final data = document.data();

      _name = data?['name'] as String? ?? '';
      _phone =
          data?['phone'] as String? ?? _phone;
      final storedPhotoUrl = data?['photoUrl'] as String? ?? '';
      if (storedPhotoUrl.trim().isNotEmpty) {
        _photoUrl = storedPhotoUrl.trim();
      }
      _bio = data?['bio'] as String? ?? '';
      _coverUrl = (data?['coverUrl'] as String? ?? '').trim();

      final rawInterests = data?['interests'];

      _interests = rawInterests is List
          ? rawInterests.whereType<String>().toList()
          : [];
    } else {
      _name = user.displayName ?? '';
      _bio = '';
      _coverUrl = '';
      _interests = [];
      await _firestore.collection('users').doc(user.uid).set({
        'name': _name,
        'email': _email,
        'phone': _phone,
        'photoUrl': _photoUrl,
        'role': 'user',
        'createdAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    }

    await _syncSellerProfile();

    notifyListeners();
  }

  Future<void> logout() async {
    if (_auth.currentUser?.isAnonymous == true) return;

    try {
      await OneSignalService().logout();
    } catch (error) {
      debugPrint('T-Shirt Art push logout failed: $error');
    }
    await _auth.signOut();
    try {
      await _auth.signInAnonymously();
    } catch (error) {
      debugPrint('Could not restart guest session: $error');
    }

    await load();
  }

  Future<void> updateProfile({
    required String name,
    required String email,
    required String phone,
    List<String>? interests,
  }) async {
    final user = _auth.currentUser;

    if (user == null) {
      throw FirebaseAuthException(
        code: 'not-authenticated',
        message: 'User is not signed in.',
      );
    }

    if (email != user.email && email.isNotEmpty) {
      await user.verifyBeforeUpdateEmail(email);
    }

    await user.updateDisplayName(name);

    final updates = <String, dynamic>{
      'name': name,
      'email': email,
      'phone': phone,
      'photoUrl': _photoUrl,
      'bio': _bio,
      'coverUrl': _coverUrl,
      'updatedAt': FieldValue.serverTimestamp(),
    };

    if (interests != null) {
      updates['interests'] = interests;
    }

    await _firestore
        .collection('users')
        .doc(user.uid)
        .set(
          updates,
          SetOptions(merge: true),
        );

    _name = name;
    _email = email;
    _phone = phone;

    if (interests != null) {
      _interests = List<String>.from(interests);
    }

    await _syncSellerProfile();

    notifyListeners();
  }

  Future<void> updateInterests(
    List<String> interests,
  ) async {
    final user = _auth.currentUser;

    if (user == null) {
      throw FirebaseAuthException(
        code: 'not-authenticated',
        message: 'User is not signed in.',
      );
    }

    await _firestore
        .collection('users')
        .doc(user.uid)
        .set({
      'interests': interests,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    _interests = List<String>.from(interests);

    notifyListeners();
  }

  Future<void> updateProfilePhoto(
    XFile imageFile,
  ) async {
    final user = _auth.currentUser;

    if (user == null) {
      throw FirebaseAuthException(
        code: 'not-authenticated',
        message: 'User is not signed in.',
      );
    }

    final imageUrl =
        await _cloudinaryService.uploadImage(imageFile);

    await user.updatePhotoURL(imageUrl);

    await _firestore
        .collection('users')
        .doc(user.uid)
        .set({
      'photoUrl': imageUrl,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    _photoUrl = imageUrl;

    await _syncSellerProfile();

    notifyListeners();
  }

  Future<void> updateBio(String bio) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw FirebaseAuthException(
        code: 'not-authenticated',
        message: 'User is not signed in.',
      );
    }

    final normalized = bio.trim();
    if (normalized.length > 240) {
      throw ArgumentError('Bio must be 240 characters or fewer.');
    }

    await _firestore.collection('users').doc(user.uid).set({
      'bio': normalized,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    _bio = normalized;
    await _syncSellerProfile();
    notifyListeners();
  }

  Future<void> updateCoverPhoto(XFile imageFile) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw FirebaseAuthException(
        code: 'not-authenticated',
        message: 'User is not signed in.',
      );
    }

    final imageUrl = await _cloudinaryService.uploadImage(imageFile);
    await _firestore.collection('users').doc(user.uid).set({
      'coverUrl': imageUrl,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    _coverUrl = imageUrl;
    await _syncSellerProfile();
    notifyListeners();
  }

  Future<void> _syncSellerProfile() async {
    final user = _auth.currentUser;

    if (user == null || user.isAnonymous) {
      return;
    }

    try {
      final userDocument = await _firestore.collection('users').doc(user.uid).get();
      final isAdmin = userDocument.data()?['role'] == 'admin';
      await _sellerProfileService.saveMyProfile(
        name: _name,
        phone: _phone,
        photoUrl: _photoUrl,
        bio: _bio,
        coverUrl: _coverUrl,
        isAdmin: isAdmin,
      );
    } catch (_) {
      // Keep authentication working even if
      // the public seller profile sync fails.
    }
  }
}
