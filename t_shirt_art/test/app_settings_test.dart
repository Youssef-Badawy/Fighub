import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:t_shirt_art/app_settings.dart';
import 'package:t_shirt_art/company_firebase.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('T-Shirt Art uses the shared default database with its own namespace', () {
    expect(CompanyFirebase.databaseId, '(default)');
    expect(CompanyFirebase.collectionPrefix, 'tshirt_art_');
  });

  test('Arabic is the default language', () async {
    final settings = AppSettings();
    await settings.loadSettings();
    expect(settings.isArabic, isTrue);
    expect(settings.locale.languageCode, 'ar');
  });

  test('language preference persists', () async {
    final settings = AppSettings();
    await settings.loadSettings();
    await settings.setLanguage('en');
    expect(settings.locale.languageCode, 'en');

    final restored = AppSettings();
    await restored.loadSettings();
    expect(restored.locale.languageCode, 'en');
  });

  test('dark mode preference persists', () async {
    final settings = AppSettings();
    await settings.loadSettings();
    await settings.setDarkMode(true);
    expect(settings.isDarkMode, isTrue);

    final restored = AppSettings();
    await restored.loadSettings();
    expect(restored.isDarkMode, isTrue);
  });
}
