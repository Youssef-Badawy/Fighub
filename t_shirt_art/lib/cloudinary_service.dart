import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

class CloudinaryService {
  static const String _cloudName = 'jcfyuify';
  static const String _workerUrl =
      'https://fighub.youssef-khaled-badawy.workers.dev';

  static const int _maxImageBytes = 25 * 1024 * 1024;
  static const int _maxVideoBytes = 100 * 1024 * 1024;
  static const int _maxAudioBytes = 25 * 1024 * 1024;
  static const Duration _uploadTimeout = Duration(minutes: 3);

  Future<void> deleteProductAssets({
    required String productId,
    required List<String> assetUrls,
  }) async {
    final urls = _cloudinaryUrls(assetUrls);
    if (urls.isEmpty) return;
    await _deleteAssets({
      'action': 'deleteCloudinaryAssets',
      'ownerType': 'product',
      'ownerId': productId,
      'assetUrls': urls,
    });
  }

  Future<void> deleteOfferAssets({
    required String offerId,
    required List<Map<String, dynamic>> items,
  }) async {
    final cleanedItems = items
        .map((item) => {
              'itemId': item['itemId'],
              'assetUrls': _cloudinaryUrls(
                (item['assetUrls'] as List? ?? []).whereType<String>().toList(),
              ),
            })
        .where((item) => (item['assetUrls'] as List).isNotEmpty)
        .toList();
    if (cleanedItems.isEmpty) return;
    await _deleteAssets({
      'action': 'deleteCloudinaryAssets',
      'ownerType': 'offer',
      'ownerId': offerId,
      'items': cleanedItems,
    });
  }

  List<String> _cloudinaryUrls(List<String> values) {
    return values
        .where((value) => value.startsWith('https://res.cloudinary.com/'))
        .toSet()
        .toList();
  }

  /// Best-effort rollback is intentionally paused until the dedicated T-Shirt Art Worker
  /// can prove that an uploaded URL is not referenced by any T-Shirt Art record.
  /// Keep this method non-throwing so a failed cleanup never masks the
  /// original upload/Firestore error or interrupts the caller's error flow.
  Future<void> deleteUnattachedAssets(List<String> assetUrls) async {
    final urls = assetUrls
        .where((url) => url.startsWith('https://res.cloudinary.com/'))
        .toSet()
        .toList();
    if (urls.isEmpty) return;

    // These assets may remain orphaned temporarily. Do not send a request
    // that is guaranteed to return 409 until authoritative reference checks
    // are implemented on the Worker.
    debugPrint(
      'T-SHIRT ART ORPHANED CLOUDINARY ASSETS: cleanup is paused for ${urls.length} asset(s).',
    );
  }

  Future<void> _deleteAssets(Map<String, dynamic> body) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw StateError('User must be signed in.');
    final idToken = await user.getIdToken();
    if (idToken == null || idToken.isEmpty) {
      throw StateError('Could not get Firebase ID token.');
    }

    final response = await http
        .post(
          Uri.parse(_workerUrl),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $idToken',
          },
          body: jsonEncode({...body, 'appId': 't_shirt_art'}),
        )
        .timeout(const Duration(seconds: 30));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError(
        'Cloudinary cleanup failed: ${response.statusCode} ${response.body}',
      );
    }
  }

  String _errorMessage(String responseBody) {
    try {
      final decoded = jsonDecode(responseBody);
      if (decoded is Map<String, dynamic>) {
        final error = decoded['error'];
        if (error is Map<String, dynamic>) {
          final message = error['message']?.toString();
          if (message != null && message.isNotEmpty) return message;
        }
        final message = decoded['message']?.toString();
        if (message != null && message.isNotEmpty) return message;
      }
    } catch (_) {
      // Preserve the original response when Cloudinary returns non-JSON.
    }
    return responseBody.length > 500
        ? responseBody.substring(0, 500)
        : responseBody;
  }

  Future<Map<String, dynamic>> _requestUploadSignature(
    String resourceType, {
    String purpose = 'standard',
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.isAnonymous) {
      throw StateError('يجب تسجيل الدخول بحساب مسجل لرفع الملفات.');
    }

    // FirebaseAuth refreshes expired tokens automatically. Avoid forcing a
    // network refresh for every media file, especially in multi-image uploads.
    final idToken = await user.getIdToken();
    if (idToken == null || idToken.isEmpty) {
      throw StateError('تعذر التحقق من الحساب قبل رفع الملف.');
    }

    late final http.Response response;
    try {
      response = await http
          .post(
            Uri.parse(_workerUrl),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $idToken',
            },
            body: jsonEncode({
              'action': 'signCloudinaryUpload',
              'appId': 't_shirt_art',
              'resourceType': resourceType,
              'purpose': purpose,
            }),
          )
          .timeout(const Duration(seconds: 20));
    } on TimeoutException {
      throw StateError('انتهت مهلة الاتصال بخادم تجهيز رفع الملف.');
    } on SocketException {
      throw StateError('تعذر الاتصال بخادم تجهيز رفع الملف.');
    }

    dynamic decoded;
    try {
      decoded = jsonDecode(response.body);
    } catch (_) {
      final body = response.body;
      throw StateError(
        'تعذر تجهيز رفع الملف (HTTP ${response.statusCode}): '
        '${body.length > 240 ? body.substring(0, 240) : body}',
      );
    }
    if (response.statusCode < 200 ||
        response.statusCode >= 300 ||
        decoded is! Map<String, dynamic>) {
      throw StateError(
        'تعذر تجهيز رفع الملف (HTTP ${response.statusCode}): ${_errorMessage(response.body)}',
      );
    }
    return decoded;
  }

  Future<String> _uploadFile({
    required String path,
    required String filename,
    required String resourceType,
    required String mediaLabel,
    required int maxBytes,
    String purpose = 'standard',
  }) async {
    final file = File(path);
    if (!await file.exists()) {
      throw StateError('ملف $mediaLabel غير موجود على الجهاز.');
    }

    final fileLength = await file.length();
    if (fileLength <= 0) {
      throw StateError('ملف $mediaLabel فارغ.');
    }
    if (fileLength > maxBytes) {
      final maxMb = (maxBytes / (1024 * 1024)).round();
      throw StateError('حجم $mediaLabel أكبر من الحد المسموح ($maxMb MB).');
    }

    final signatureData = await _requestUploadSignature(
      resourceType,
      purpose: purpose,
    );
    final cloudName = signatureData['cloudName'] as String? ?? _cloudName;
    final apiKey = signatureData['apiKey'] as String? ?? '';
    final timestamp = signatureData['timestamp']?.toString() ?? '';
    final signature = signatureData['signature'] as String? ?? '';
    final folder = signatureData['folder'] as String? ?? 'fighub';

    if (apiKey.isEmpty || timestamp.isEmpty || signature.isEmpty) {
      throw StateError('بيانات التوقيع الآمن من خادم T-Shirt Art غير مكتملة.');
    }

    final uri = Uri.parse(
      'https://api.cloudinary.com/v1_1/$cloudName/$resourceType/upload',
    );
    final request = http.MultipartRequest('POST', uri)
      ..fields['api_key'] = apiKey
      ..fields['timestamp'] = timestamp
      ..fields['signature'] = signature
      ..fields['folder'] = folder
      ..files.add(
        await http.MultipartFile.fromPath(
          'file',
          path,
          filename: filename,
        ),
      );

    try {
      final streamedResponse =
          await request.send().timeout(_uploadTimeout);
      final responseBody = await streamedResponse.stream
          .bytesToString()
          .timeout(const Duration(seconds: 30));

      if (streamedResponse.statusCode < 200 ||
          streamedResponse.statusCode >= 300) {
        throw StateError(
          'Cloudinary $mediaLabel upload failed '
          '(${streamedResponse.statusCode}): ${_errorMessage(responseBody)}',
        );
      }

      final decoded = jsonDecode(responseBody);
      if (decoded is! Map<String, dynamic>) {
        throw StateError('Cloudinary returned an invalid response.');
      }
      final secureUrl = decoded['secure_url'] as String?;
      if (secureUrl == null || secureUrl.isEmpty) {
        throw StateError('Cloudinary did not return a secure URL.');
      }
      return secureUrl;
    } on TimeoutException {
      throw StateError(
        'انتهت مهلة رفع $mediaLabel. تحقق من الاتصال وحاول مرة أخرى.',
      );
    } on SocketException {
      throw StateError('تعذر الاتصال بخدمة رفع $mediaLabel.');
    }
  }

  /// Catalog artwork uses the authenticated Worker signature and is restricted
  /// server-side to users whose Firestore role is admin.
  Future<String> uploadCatalogImage(XFile imageFile) {
    return _uploadFile(
      path: imageFile.path,
      filename: imageFile.name,
      resourceType: 'image',
      mediaLabel: 'صورة الكتالوج',
      maxBytes: _maxImageBytes,
      purpose: 'catalog',
    );
  }
  Future<String> uploadImage(XFile imageFile) {
    return _uploadFile(
      path: imageFile.path,
      filename: imageFile.name,
      resourceType: 'image',
      mediaLabel: 'الصورة',
      maxBytes: _maxImageBytes,
    );
  }

  /// Upload multiple photos in small parallel batches without flooding the
  /// device connection or Cloudinary.
  Future<List<String>> uploadImages(
    List<XFile> imageFiles, {
    int concurrency = 3,
  }) async {
    if (imageFiles.isEmpty) return const <String>[];
    final safeConcurrency = concurrency.clamp(1, 4).toInt();
    final uploadedUrls = <String>[];
    try {
      for (var offset = 0; offset < imageFiles.length; offset += safeConcurrency) {
        final batch = imageFiles.skip(offset).take(safeConcurrency);
        final results = await Future.wait(
          batch.map((file) async {
            try {
              return _UploadResult(url: await uploadImage(file));
            } catch (error) {
              return _UploadResult(error: error);
            }
          }),
        );
        for (final result in results) {
          if (result.url != null) uploadedUrls.add(result.url!);
        }
        final failed = results.where((result) => result.error != null);
        if (failed.isNotEmpty) throw StateError(failed.first.error.toString());
      }
      return uploadedUrls;
    } catch (_) {
      try {
        await deleteUnattachedAssets(uploadedUrls);
      } catch (cleanupError, stackTrace) {
        debugPrint('T-SHIRT ART PARTIAL UPLOAD CLEANUP ERROR: $cleanupError');
        debugPrintStack(stackTrace: stackTrace);
      }
      rethrow;
    }
  }

  Future<String> uploadAudio(String audioPath) {
    return _uploadFile(
      path: audioPath,
      filename: 'voice_message.m4a',
      resourceType: 'video',
      mediaLabel: 'الرسالة الصوتية',
      maxBytes: _maxAudioBytes,
    );
  }

  Future<String> uploadVideo(XFile videoFile) {
    return _uploadFile(
      path: videoFile.path,
      filename: videoFile.name,
      resourceType: 'video',
      mediaLabel: 'الفيديو',
      maxBytes: _maxVideoBytes,
    );
  }

}


class _UploadResult {
  final String? url;
  final Object? error;

  const _UploadResult({this.url, this.error});
}
