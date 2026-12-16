import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:knowhub/src/ui/theme.dart';
import 'package:knowhub/src/ui/widgets/markdown_view.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Widget wrap(Widget child) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [Locale('zh', 'CN')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: Scaffold(body: child),
    );
  }

  testWidgets('fenced code block renders a copy button that copies its code', (
    tester,
  ) async {
    String? copied;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            final args = call.arguments as Map;
            copied = args['text'] as String?;
          }
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null),
    );

    const notes = '''
# 标题

正文里有行内代码 `inline()`，不应出现复制按钮。

```dart
final a = 1;
print(a);
```
''';

    await tester.pumpWidget(wrap(const MarkdownView(data: notes)));
    await tester.pump(const Duration(seconds: 1));

    // Only the fenced block gets a copy button.
    expect(find.text('复制'), findsOneWidget);
    expect(find.text('dart'), findsOneWidget);

    await tester.tap(find.text('复制'));
    await tester.pump();

    expect(copied, 'final a = 1;\nprint(a);');
    expect(find.text('已复制'), findsOneWidget);

    // The button label returns to normal after the confirmation delay.
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('复制'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('plain text renders without any copy button', (tester) async {
    await tester.pumpWidget(wrap(const MarkdownView(data: '只有一段普通文字。')));
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('复制'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
