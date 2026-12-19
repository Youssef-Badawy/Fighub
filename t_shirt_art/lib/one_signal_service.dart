import 'package:onesignal_flutter/onesignal_flutter.dart';

class OneSignalService {
  static bool _initialized = false;
  // Public OneSignal App ID for the Android package com.tshirtart.app.
  static const String appId =
      '50024cff-f0ed-40f2-8128-2c5382807079';

  bool get isConfigured => appId.isNotEmpty;

  Future<void> initialize({
    required String userId,
  }) async {
    if (!isConfigured || userId.isEmpty) return;

    if (!_initialized) {
      OneSignal.Debug.setLogLevel(OSLogLevel.verbose);
      OneSignal.initialize(appId);
      _initialized = true;
    }
    await OneSignal.login(userId);
    await OneSignal.Notifications.requestPermission(true);
  }

  Future<void> requestPermission() async {
    if (!isConfigured) return;
    await OneSignal.Notifications.requestPermission(true);
  }

  Future<void> logout() async {
    if (!isConfigured) return;
    await OneSignal.logout();
  }
}
