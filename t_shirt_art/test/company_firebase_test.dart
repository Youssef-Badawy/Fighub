import 'package:flutter_test/flutter_test.dart';
import 'package:t_shirt_art/company_firebase.dart';

void main() {
  group('CompanyFirebase collection namespace', () {
    test('prefixes T-Shirt Art top-level collections', () {
      expect(CompanyFirebase.collectionName('products'), 'tshirt_art_products');
      expect(CompanyFirebase.collectionName('users'), 'tshirt_art_users');
      expect(CompanyFirebase.collectionName('chats'), 'tshirt_art_chats');
    });

    test('rejects empty or nested paths as root collection names', () {
      expect(() => CompanyFirebase.collectionName(''), throwsArgumentError);
      expect(() => CompanyFirebase.collectionName('users/notifications'), throwsArgumentError);
    });
  });
}
