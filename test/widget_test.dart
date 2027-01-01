import 'package:flutter_test/flutter_test.dart';
import 'package:rafi_shop/main.dart';

void main() {
  testWidgets('Rafi Shop opens with customer navigation', (tester) async {
    await tester.pumpWidget(const RafiShopApp());
    await tester.pump();
    expect(find.text('Rafi Shop'), findsOneWidget);
    expect(find.text('Find something\nyou’ll love.'), findsOneWidget);
    expect(find.text('Shop'), findsOneWidget);
    expect(find.text('Account'), findsOneWidget);
  });
}
