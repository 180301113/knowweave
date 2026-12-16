import 'package:flutter_test/flutter_test.dart';
import 'package:knowhub/src/data/models.dart';
import 'package:knowhub/src/ui/entry_detail_page.dart';
import 'package:knowhub/src/ui/library_filter.dart';
import 'package:knowhub/src/ui/sidebar.dart';
import 'package:knowhub/src/ui/theme.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const domain = DomainNode(
    id: 'd1',
    name: '深度学习',
    sortOrder: 0,
    entryCount: 3,
    unfiledCount: 1,
  );
  const topic = TopicNode(
    id: 't1',
    domainId: 'd1',
    name: '基础',
    sortOrder: 0,
    entryCount: 2,
  );
  const sidebar = SidebarData(domains: [domain], topics: [topic]);

  final entry = EntryDetailData(
    id: 'e1',
    title: '测试条目',
    notes: '# 小节\n\n正文内容，引用 [[关联条目]]。',
    domainId: 'd1',
    domainName: '深度学习',
    topicId: 't1',
    topicName: '基础',
    sourceLinks: const [
      SourceLink(url: 'https://openusd.org', label: 'OpenUSD 文档'),
    ],
    tags: const ['示例'],
    attachments: const [],
    outgoingLinks: const [RelatedEntry(id: 'e2', title: '关联条目')],
    incomingLinks: const [],
    createdAt: DateTime.utc(2026, 1, 1),
    updatedAt: DateTime.utc(2026, 1, 2),
  );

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

  testWidgets('desktop panes render sidebar and article detail', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      wrap(
        Row(
          children: [
            SizedBox(
              width: 268,
              child: Sidebar(
                data: sidebar,
                selection: const LibrarySelection.all(),
                onSelectAll: () {},
                onSelectRecent: () {},
                onSelectDomain: (_) {},
                onSelectUnfiled: (_) {},
                onSelectTopic: (_, _) {},
                onOpenSettings: () {},
                onOpenGuide: () {},
              ),
            ),
            Expanded(
              child: EntryDetailPanel(entry: entry, onOpenEntry: (_) {}),
            ),
          ],
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('全部条目'), findsOneWidget);
    expect(find.text('测试条目'), findsOneWidget);
    expect(find.text('OpenUSD 文档'), findsOneWidget);
    expect(find.textContaining('正文内容', findRichText: true), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('article detail fits a phone-width screen', (tester) async {
    tester.view.physicalSize = const Size(400, 860);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      wrap(
        EntryDetailPanel(
          entry: entry,
          onOpenEntry: (_) {},
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 48),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('测试条目'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
