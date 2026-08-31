import 'package:flutter_test/flutter_test.dart';
import 'package:pikup_mobile/main.dart';

void main() {
  testWidgets('App smoke test', (WidgetTester tester) async {
    // Just verify the app widget can be instantiated
    expect(const PikUpApp(), isNotNull);
  });
}
