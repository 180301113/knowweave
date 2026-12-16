import 'package:flutter_test/flutter_test.dart';
import 'package:knowhub/src/ui/guide_page.dart';
import 'package:knowhub/src/ui/theme.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Widget wrap(Widget child) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [Locale('zh', 'CN')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: child,
    );
  }

  testWidgets('guide renders markdown content and a way back', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const markdown = '''
# 入门教程标题

第一段正文。

## 第二步

- 列表项一
- 列表项二

> 引用提示
''';

    await tester.pumpWidget(wrap(const GuidePage(markdown: markdown)));
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('入门教程'), findsOneWidget);
    expect(find.text('入门教程标题'), findsOneWidget);
    expect(find.textContaining('第一段正文', findRichText: true), findsOneWidget);
    expect(find.textContaining('列表项一', findRichText: true), findsOneWidget);
    expect(find.text('开始使用'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('guide fits a phone-width screen', (tester) async {
    tester.view.physicalSize = const Size(400, 860);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(wrap(const GuidePage(markdown: '# 手机教程\n\n正文内容。')));
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('手机教程'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
