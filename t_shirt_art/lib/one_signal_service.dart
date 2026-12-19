import 'package:onesignal_flutter/onesignal_flutter.dart';

class OneSignalService {
  // A separate OneSignal app registration is required for the Android
  // package com.tshirtart.app. The company can still use one OneSignal
  // organization and shared REST credentials in its Worker.
  static const String appId =
      'REPLACE_WITH_T_SHIRT_ART_ONESIGNAL_APP_ID';

  bool get isConfigured =>
      appId.isNotEmpty &&
      appId != 'REPLACE_WITH_T_SHIRT_ART_ONESIGNAL_APP_ID';

  Future<void> initialize({
    required String userId,
  }) async {
    if (!isConfigured || userId.isEmpty) return;

    OneSignal.Debug.setLogLevel(OSLogLevel.verbose);
    OneSignal.initialize(appId);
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
