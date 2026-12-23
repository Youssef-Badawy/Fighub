import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';

/// Authentication is shared, but every T-Shirt Art business collection is
/// isolated by a dedicated top-level collection prefix in the default DB.
class CompanyFirebase {
  CompanyFirebase._();

  static const String databaseId = '(default)';
  static const String collectionPrefix = 'tshirt_art_';

  static FirebaseFirestore get firestore => FirebaseFirestore.instanceFor(
        app: Firebase.app(),
        databaseId: databaseId,
      );

  /// Use only for top-level T-Shirt Art collections. Nested subcollections
  /// (messages, items, notifications, etc.) keep their local names.
  static String collectionName(String name) {
    if (name.isEmpty || name.contains('/')) {
      throw ArgumentError.value(name, 'name', 'Expected a top-level collection');
    }
    return '$collectionPrefix$name';
  }

  static CollectionReference<Map<String, dynamic>> collection(String name) {
    return firestore.collection(collectionName(name));
  }
}
