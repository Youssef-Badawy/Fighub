import 'package:flutter_test/flutter_test.dart';

import 'package:fighub/chat_order_merge.dart';

void main() {
  group('mergeChatItems', () {
    test('keeps legacy-only records when normalized records are partial', () {
      final merged = mergeChatItems(
        normalized: [
          {
            'source': 'product',
            'productId': 'new-product',
            'itemName': 'New product',
            'status': 'Reserved',
          },
        ],
        legacy: [
          {
            'source': 'product',
            'productId': 'old-product',
            'itemName': 'Legacy product',
            'status': 'Reserved',
          },
        ],
      );

      expect(merged, hasLength(2));
      expect(merged.map((item) => item['productId']),
          containsAll(['new-product', 'old-product']));
    });

    test('prefers normalized data and preserves legacy review quarantine', () {
      final merged = mergeChatItems(
        normalized: [
          {
            'source': 'offer',
            'offerId': 'offer-1',
            'itemId': 'item-1',
            'itemName': 'Authoritative name',
            'price': '250',
            'status': 'Reserved',
          },
        ],
        legacy: [
          {
            'source': 'offer',
            'offerId': 'offer-1',
            'itemId': 'item-1',
            'itemName': 'Stale name',
            'price': '1',
            'status': 'NeedsReview',
          },
        ],
      );

      expect(merged, hasLength(1));
      expect(merged.single['itemName'], 'Authoritative name');
      expect(merged.single['price'], '250');
      expect(merged.single['status'], 'NeedsReview');
    });

    test('does not conflate offer and ordinary-product identities', () {
      final merged = mergeChatItems(
        normalized: [
          {
            'source': 'offer',
            'offerId': 'same-id',
            'itemId': 'same-item',
            'status': 'Reserved',
          },
        ],
        legacy: [
          {
            'source': 'product',
            'productId': 'same-item',
            'status': 'Reserved',
          },
        ],
      );

      expect(merged, hasLength(2));
    });

    test('uses a stable record identifier when source identifiers are absent', () {
      final merged = mergeChatItems(
        normalized: [
          {'saleId': 'sale-1', 'status': 'Settled'},
        ],
        legacy: [
          {'saleId': 'sale-1', 'status': 'Settled'},
        ],
      );

      expect(merged, hasLength(1));
    });
  });
}
