import 'package:flutter_test/flutter_test.dart';
import 'package:rafi_shop/product_pricing.dart';

void main() {
  test('highest eligible bulk tier applies to every unit', () {
    final tiers = [
      {'min_quantity': 10, 'mode': 'percent', 'value': 20},
      {'min_quantity': 5, 'mode': 'fixed', 'value': 90},
    ];
    expect(productUnitPrice(100, tiers, 4), 100);
    expect(productUnitPrice(100, tiers, 5), 90);
    expect(productUnitPrice(100, tiers, 10), 80);
  });
}
