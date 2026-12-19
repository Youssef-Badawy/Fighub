import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'app_localizations.dart';
import 'app_settings.dart';
import 'auth_manager.dart';
import 'auth_page.dart';
import 'chat_list_page.dart';
import 'firebase_options.dart';
import 'print_marketplace_page.dart';
import 'settings_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final settings = AppSettings();
  try {
    await settings.loadSettings().timeout(const Duration(seconds: 3));
  } catch (error) {
    debugPrint('T-Shirt Art settings load skipped: $error');
  }

  var firebaseReady = false;
  String? startupError;
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    firebaseReady = true;
  } catch (error, stackTrace) {
    startupError = error.toString();
    debugPrint('T-Shirt Art Firebase initialization failed: $error');
    debugPrintStack(stackTrace: stackTrace);
  }

  final authManager = firebaseReady ? AuthManager() : null;

  // Render the first frame without waiting for anonymous sign-in or remote
  // profile reads. Both used to add several seconds to cold startup.
  runApp(TShirtArtApp(
    settings: settings,
    authManager: authManager,
    firebaseReady: firebaseReady,
    startupError: startupError,
  ));

  if (authManager != null) {
    unawaited(() async {
      // Keep guest browsing available, but never hold the first frame while
      // Firebase creates or restores the guest session.
      if (FirebaseAuth.instance.currentUser == null) {
        try {
          await FirebaseAuth.instance
              .signInAnonymously()
              .timeout(const Duration(seconds: 12));
        } catch (error) {
          debugPrint('T-Shirt Art guest session deferred: $error');
        }
      }

      try {
        await authManager.load().timeout(const Duration(seconds: 9));
      } catch (error, stackTrace) {
        debugPrint('T-Shirt Art background account load failed: $error');
        debugPrintStack(stackTrace: stackTrace);
      }
    }());
  }
}

class TShirtArtApp extends StatefulWidget {
  final AppSettings settings;
  final AuthManager? authManager;
  final bool firebaseReady;
  final String? startupError;

  const TShirtArtApp({
    super.key,
    required this.settings,
    required this.authManager,
    required this.firebaseReady,
    this.startupError,
  });

  @override
  State<TShirtArtApp> createState() => _TShirtArtAppState();
}

class _TShirtArtAppState extends State<TShirtArtApp> {
  @override
  void initState() {
    super.initState();
    widget.settings.addListener(_refresh);
    widget.authManager?.addListener(_refresh);
  }

  @override
  void dispose() {
    widget.settings.removeListener(_refresh);
    widget.authManager?.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    const royalBlue = Color(0xFF5146E5);
    const berry = Color(0xFFE84D83);
    const sunshine = Color(0xFFFFC857);
    const mint = Color(0xFF39BFA3);
    const warmWhite = Color(0xFFFFFCF6);

    final lightScheme = ColorScheme.fromSeed(
      seedColor: royalBlue,
      brightness: Brightness.light,
    ).copyWith(
      primary: royalBlue,
      onPrimary: Colors.white,
      secondary: berry,
      onSecondary: Colors.white,
      tertiary: sunshine,
      onTertiary: const Color(0xFF493400),
      surface: warmWhite,
      primaryContainer: const Color(0xFFE9E6FF),
      secondaryContainer: const Color(0xFFFFE3ED),
      tertiaryContainer: const Color(0xFFFFF1C9),
      outline: const Color(0xFFD9D4E8),
    );

    final darkScheme = ColorScheme.fromSeed(
      seedColor: royalBlue,
      brightness: Brightness.dark,
    ).copyWith(
      primary: const Color(0xFFA9A1FF),
      secondary: const Color(0xFFFF91B5),
      tertiary: sunshine,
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
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: lightScheme,
        scaffoldBackgroundColor: warmWhite,
        appBarTheme: const AppBarTheme(
          backgroundColor: warmWhite,
          foregroundColor: Color(0xFF29234D),
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          centerTitle: false,
        ),
        floatingActionButtonTheme: const FloatingActionButtonThemeData(
          backgroundColor: mint,
          foregroundColor: Colors.white,
        ),
        snackBarTheme: SnackBarThemeData(
          behavior: SnackBarBehavior.floating,
          backgroundColor: const Color(0xFF29234D),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFFF5F2FF),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide.none,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: Color(0xFFE5E0F4)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: royalBlue, width: 1.6),
          ),
        ),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorScheme: darkScheme,
      ),
      home: widget.firebaseReady
          ? Builder(
              builder: (context) => PrintMarketplacePage(
                onOpenAccount: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => AuthPage(
                      authManager: widget.authManager!,
                      onAuthenticated: () => Navigator.pop(context),
                    ),
                  ),
                ),
                onOpenSettings: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => SettingsPage(
                      settings: widget.settings,
                      onOpenAccount: () {
                        Navigator.pop(context);
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => AuthPage(
                              authManager: widget.authManager!,
                              onAuthenticated: () => Navigator.pop(context),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                onOpenChats: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const ChatListPage(productNames: []),
                  ),
                ),
              ),
            )
          : _FirebaseSetupRequired(error: widget.startupError),
    );
  }
}

class _FirebaseSetupRequired extends StatelessWidget {
  final String? error;

  const _FirebaseSetupRequired({this.error});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 104,
                  height: 104,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [colors.primary, colors.secondary],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(32),
                  ),
                  child: const Icon(
                    Icons.palette_rounded,
                    color: Colors.white,
                    size: 54,
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  'T-Shirt Art',
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w900,
                        color: colors.primary,
                      ),
                ),
                const SizedBox(height: 12),
                Text(
                  'كل فكرة حلوة تستاهل تتطبع 🎨',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'التطبيق جاهز للعرض، ويتبقى ربط إعدادات Firebase الخاصة بتطبيق T-Shirt Art داخل مشروع الشركة المشترك.',
                  textAlign: TextAlign.center,
                ),
                if (error != null) ...[
                  const SizedBox(height: 18),
                  Text(
                    'يلزم إكمال إعداد الربط قبل تشغيل المتجر.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: colors.error,
                        ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
