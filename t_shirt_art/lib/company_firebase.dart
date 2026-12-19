import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';

/// Company-wide identity is shared through Firebase Authentication.
/// Each app gets its own named Firestore database in the same Firebase project.
class CompanyFirebase {
  CompanyFirebase._();

  static const String databaseId = 'tshirt-art';

  static FirebaseFirestore get firestore => FirebaseFirestore.instanceFor(
        app: Firebase.app(),
        databaseId: databaseId,
      );
}
