import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'app_localizations.dart';
import 'app_settings.dart';
import 'auth_manager.dart';
import 'account_page.dart';
import 'auth_page.dart';
import 'brand_logo.dart';
import 'chat_list_page.dart';
import 'company_firebase.dart';
import 'firebase_options.dart';
import 'one_signal_service.dart';
import 'print_marketplace_page.dart';
import 'settings_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const TShirtArtBootstrap());
}

/// Shows the branded first frame immediately, then initializes local settings,
/// OneSignal and Firebase without leaving the user on a blank native window.
class TShirtArtBootstrap extends StatefulWidget {
  const TShirtArtBootstrap({super.key});

  @override
  State<TShirtArtBootstrap> createState() => _TShirtArtBootstrapState();
}

class _TShirtArtBootstrapState extends State<TShirtArtBootstrap> {
  final AppSettings _settings = AppSettings();

  bool? _firebaseReady;
  AuthManager? _authManager;
  String? _startupError;

  @override
  void initState() {
    super.initState();
    unawaited(_initialize());
  }

  Future<void> _initialize() async {
    // Register this installation with OneSignal even for guest users.
    // Firebase-authenticated users are linked later by AuthManager.login/load.
    unawaited(
      OneSignalService()
          .initialize(requestPermission: true)
          .catchError((Object error, StackTrace stackTrace) {
        debugPrint('T-Shirt Art OneSignal initialization failed: $error');
      }),
    );

    final settingsFuture = _settings
        .loadSettings()
        .timeout(const Duration(seconds: 3))
        .catchError((Object error, StackTrace stackTrace) {
      debugPrint('T-Shirt Art settings load skipped: $error');
    });

    var firebaseReady = false;
    String? startupError;
    try {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      ).timeout(const Duration(seconds: 15));
      firebaseReady = true;
    } catch (error, stackTrace) {
      startupError = error.toString();
      debugPrint('T-Shirt Art Firebase initialization failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    }

    await settingsFuture;
    if (!mounted) return;

    final manager = firebaseReady ? AuthManager() : null;
    setState(() {
      _firebaseReady = firebaseReady;
      _startupError = startupError;
      _authManager = manager;
    });

    if (manager == null) return;

    unawaited(() async {
      // Guest sign-in and profile reads happen after the first frame.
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
        await manager.load().timeout(const Duration(seconds: 9));
      } catch (error, stackTrace) {
        debugPrint('T-Shirt Art background account load failed: $error');
        debugPrintStack(stackTrace: stackTrace);
      }
    }());
  }

  @override
  Widget build(BuildContext context) {
    if (_firebaseReady == null) {
      return const _TShirtArtSplash();
    }

    return TShirtArtApp(
      settings: _settings,
      authManager: _authManager,
      firebaseReady: _firebaseReady!,
      startupError: _startupError,
    );
  }
}

class _TShirtArtSplash extends StatelessWidget {
  const _TShirtArtSplash();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF5146E5),
        ),
      ),
      home: Scaffold(
        backgroundColor: const Color(0xFFFFFCF6),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 116,
                height: 116,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF5146E5), Color(0xFFE84D83)],
                  ),
                  borderRadius: BorderRadius.circular(34),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF5146E5).withValues(alpha: .22),
                      blurRadius: 28,
                      offset: const Offset(0, 12),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: TShirtArtLogo.image(
                    fit: BoxFit.contain,
                  ),
                ),
              ),
              const SizedBox(height: 24),
              const Text(
                'T-Shirt Art',
                style: TextStyle(
                  color: Color(0xFF30294F),
                  fontSize: 28,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'كل فكرة حلوة تستاهل تتطبع 🎨',
                style: TextStyle(
                  color: Color(0xFF716B86),
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 28),
              const SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(strokeWidth: 2.5),
              ),
            ],
          ),
        ),
      ),
    );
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
    // Also cover returning customers whose authenticated session is restored
    // automatically when the app starts, not only users who sign in manually.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_showFirstOrderGiftOffer());
    });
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

  /// Resolve the current Firebase session from the auth stream before
  /// choosing the account destination. This avoids routing a registered
  /// user back to sign-in while Firebase is restoring its persisted session.
  Future<void> _openAccount(BuildContext context) async {
    final user = await FirebaseAuth.instance.authStateChanges().first;
    if (!mounted || !context.mounted) return;

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) {
          if (user != null && !user.isAnonymous) {
            return AccountPage(authManager: widget.authManager!);
          }
          return AuthPage(
            authManager: widget.authManager!,
            onAuthenticated: () => Navigator.pop(context),
          );
        },
      ),
    );

    await _showFirstOrderGiftOffer();
  }

  Future<void> _showFirstOrderGiftOffer() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.isAnonymous || !mounted) return;

    try {
      final profile = await CompanyFirebase.collection('users')
          .doc(user.uid)
          .get()
          .timeout(const Duration(seconds: 5));
      if (!mounted || profile.data()?['role'] == 'admin') return;

      final preferences = await SharedPreferences.getInstance();
      final seenKey = 'tshirt_art_first_order_gift_seen_${user.uid}';
      if (preferences.getBool(seenKey) == true || !mounted) return;

      // Persist before showing so rebuilds or returning from the dialog never
      // show the same welcome offer repeatedly on this installation.
      await preferences.setBool(seenKey, true);
      if (!mounted) return;

      await showDialog<void>(
        context: context,
        barrierDismissible: true,
        builder: (dialogContext) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            backgroundColor: const Color(0xFFFFF8E8),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(28),
            ),
            icon: const Icon(
              Icons.card_giftcard_rounded,
              size: 54,
              color: Color(0xFFE89B27),
            ),
            title: const Text(
              '🎉 هديتك علينا مع أول طلب!',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Color(0xFF493414),
                fontWeight: FontWeight.w900,
              ),
            ),
            content: const Text(
              'اطلب أي قطعة من T-Shirt Art واختار قطعة تانية هدية من اختيارك 🎁\n\nابعتلنا اختيارك في المحادثة مع طلبك الأول، وهنأكد معاك تفاصيل الهدية.',
              textAlign: TextAlign.center,
              style: TextStyle(
                height: 1.65,
                color: Color(0xFF65502D),
                fontWeight: FontWeight.w600,
              ),
            ),
            actionsAlignment: MainAxisAlignment.center,
            actions: [
              FilledButton.icon(
                onPressed: () => Navigator.pop(dialogContext),
                icon: const Icon(Icons.shopping_bag_outlined),
                label: const Text('يلا نتسوق'),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF5146E5),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 13,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    } catch (error, stackTrace) {
      debugPrint('T-Shirt Art first-order gift offer skipped: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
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
                onOpenAccount: () => _openAccount(context),
                onOpenSettings: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => SettingsPage(
                      settings: widget.settings,
                      onOpenAccount: () {
                        Navigator.pop(context);
                        unawaited(_openAccount(context));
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
