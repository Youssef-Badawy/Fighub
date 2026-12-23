import 'package:onesignal_flutter/onesignal_flutter.dart';

class OneSignalService {
  static bool _initialized = false;
  static Future<void>? _initializing;

  // Public OneSignal App ID for the Android package com.tshirtart.app.
  static const String appId = '50024cff-f0ed-40f2-8128-2c5382807079';

  bool get isConfigured => appId.isNotEmpty;

  Future<void> _ensureInitialized() async {
    if (_initialized) return;

    _initializing ??= () async {
      OneSignal.Debug.setLogLevel(OSLogLevel.verbose);
      await OneSignal.initialize(appId);
      _initialized = true;
    }();

    try {
      await _initializing;
    } finally {
      if (!_initialized) {
        _initializing = null;
      }
    }
  }

  /// Initializes a device-scoped OneSignal user even before app registration.
  /// Pass [userId] after Firebase authentication to associate the subscription
  /// with the signed-in account.
  Future<void> initialize({
    String? userId,
    bool requestPermission = false,
  }) async {
    if (!isConfigured) return;

    await _ensureInitialized();

    final normalizedUserId = userId?.trim();
    if (normalizedUserId != null && normalizedUserId.isNotEmpty) {
      await OneSignal.login(normalizedUserId);
    }

    if (requestPermission) {
      await OneSignal.Notifications.requestPermission(true);
    }
  }

  Future<void> requestPermission() async {
    if (!isConfigured) return;
    await _ensureInitialized();
    await OneSignal.Notifications.requestPermission(true);
  }

  Future<void> logout() async {
    if (!isConfigured || !_initialized) return;
    await OneSignal.logout();
  }
}
