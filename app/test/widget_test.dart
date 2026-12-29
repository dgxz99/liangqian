import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liangqian/main.dart';

void main() {
  testWidgets('Liangqian bootstrap app renders', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: LiangqianBootstrapApp()));
    expect(find.text('两钱 · 初始化中'), findsOneWidget);
  });
}
