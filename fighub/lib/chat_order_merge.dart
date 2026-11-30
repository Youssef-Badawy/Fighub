String? chatItemIdentity(Map<String, dynamic> item) {
  final source = (item['source'] ?? '').toString();
  if (source == 'offer') {
    final offerId = (item['offerId'] ?? '').toString();
    final itemId = (item['itemId'] ?? '').toString();
    if (offerId.isNotEmpty && itemId.isNotEmpty) {
      return 'offer:$offerId:$itemId';
    }
  }

  final productId = (item['productId'] ??
          item['sourcePrintProductId'] ??
          item['itemId'] ??
          '')
      .toString();
  if (productId.isNotEmpty) {
    return '${source.isEmpty ? 'product' : source}:$productId';
  }

  final saleId = (item['saleId'] ?? item['orderId'] ?? item['id'] ?? '')
      .toString();
  return saleId.isEmpty ? null : 'record:$saleId';
}

/// Prefer normalized records, but retain legacy-only items during migration.
/// A legacy NeedsReview marker must continue to quarantine its matching item.
List<Map<String, dynamic>> mergeChatItems({
  required List<Map<String, dynamic>> normalized,
  required List<Map<String, dynamic>> legacy,
}) {
  final merged = <Map<String, dynamic>>[];
  final indexes = <String, int>{};

  for (final item in normalized) {
    final copy = Map<String, dynamic>.from(item);
    final key = chatItemIdentity(copy);
    if (key == null || indexes.containsKey(key)) {
      merged.add(copy);
      continue;
    }
    indexes[key] = merged.length;
    merged.add(copy);
  }

  for (final item in legacy) {
    final copy = Map<String, dynamic>.from(item);
    final key = chatItemIdentity(copy);
    final existingIndex = key == null ? null : indexes[key];
    if (existingIndex == null) {
      if (key != null) indexes[key] = merged.length;
      merged.add(copy);
      continue;
    }

    if (copy['status'] == 'NeedsReview') {
      merged[existingIndex] = {
        ...merged[existingIndex],
        'status': 'NeedsReview',
      };
    }
  }

  return merged;
}
