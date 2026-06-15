import 'package:flutter_test/flutter_test.dart';
import 'package:rain_app/main.dart';

void main() {
  testWidgets('shows the rain forecast button', (WidgetTester tester) async {
    await tester.pumpWidget(const RainApp());

    expect(find.text('雨予報アプリ'), findsOneWidget);
    expect(find.text('現在地から雨予報を確認'), findsOneWidget);
  });
}
