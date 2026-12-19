import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'auth_manager.dart';
import 'auth_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'app_localizations.dart';
import 'app_settings.dart';
import 'chat_list_page.dart';
import 'firebase_options.dart';
import 'print_marketplace_page.dart';
import 'settings_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  if (FirebaseAuth.instance.currentUser == null) {
    try { await FirebaseAuth.instance.signInAnonymously().timeout(const Duration(seconds: 12)); } catch (_) {}
  }
  final settings = AppSettings();
  await settings.loadSettings();
  final authManager = AuthManager();
  try { await authManager.load().timeout(const Duration(seconds: 10)); } catch (_) {}
  runApp(TShirtArtApp(settings: settings, authManager: authManager));
}

class TShirtArtApp extends StatefulWidget {
  final AppSettings settings;
  final AuthManager authManager;
  const TShirtArtApp({super.key, required this.settings, required this.authManager});

  @override
  State<TShirtArtApp> createState() => _TShirtArtAppState();
}

class _TShirtArtAppState extends State<TShirtArtApp> {
  @override
  void initState() {
    super.initState();
    widget.settings.addListener(_refresh);
  }

  @override
  void dispose() {
    widget.settings.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    const navy = Color(0xFF171B8F);
    const burgundy = Color(0xFF8D111C);
    const gold = Color(0xFFE9B94D);
    final scheme = ColorScheme.fromSeed(seedColor: navy).copyWith(
      primary: navy,
      secondary: burgundy,
      tertiary: gold,
    );

    return MaterialApp(
      title: 'T-Shirt Art',
      debugShowCheckedModeBanner: false,
      locale: widget.settings.locale,
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      themeMode: widget.settings.themeMode,
      theme: ThemeData(useMaterial3: true, colorScheme: scheme, scaffoldBackgroundColor: const Color(0xFFFFFBF1)),
      darkTheme: ThemeData(useMaterial3: true, brightness: Brightness.dark, colorScheme: ColorScheme.fromSeed(seedColor: navy, brightness: Brightness.dark)),
      home: Builder(builder: (context) => PrintMarketplacePage(
        onOpenAccount: () => Navigator.push(context, MaterialPageRoute(builder: (_) => AuthPage(authManager: widget.authManager, onAuthenticated: () => Navigator.pop(context)))),
        onOpenSettings: () => Navigator.push(context, MaterialPageRoute(builder: (_) => SettingsPage(settings: widget.settings, onOpenAccount: () { Navigator.pop(context); Navigator.push(context, MaterialPageRoute(builder: (_) => AuthPage(authManager: widget.authManager, onAuthenticated: () => Navigator.pop(context)))); }))),
        onOpenChats: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ChatListPage(productNames: []))),
      )),
    );
  }
}
