import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma_x/main.dart';

void main() {
  testWidgets('LumaXApp renders shell with navigation tabs', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: LumaXApp()));

    expect(find.text('Luma-X · 首页'), findsOneWidget);
    expect(find.text('未连接'), findsOneWidget);
  });
}
