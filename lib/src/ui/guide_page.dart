import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'theme.dart';
import 'widgets/markdown_view.dart';

/// In-app getting-started guide. The content lives in
/// `assets/guide/getting_started.md` so it can be edited without touching
/// widget code.
class GuidePage extends StatefulWidget {
  const GuidePage({super.key, this.markdown});

  /// Overrides the bundled document; used by tests.
  final String? markdown;

  static const String assetPath = 'assets/guide/getting_started.md';

  @override
  State<GuidePage> createState() => _GuidePageState();
}

class _GuidePageState extends State<GuidePage> {
  String? _content;

  @override
  void initState() {
    super.initState();
    if (widget.markdown != null) {
      _content = widget.markdown;
    } else {
      _load();
    }
  }

  Future<void> _load() async {
    final text = await rootBundle.loadString(GuidePage.assetPath);
    if (!mounted) return;
    setState(() => _content = text);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('入门教程'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: FilledButton.tonal(
              onPressed: () => Navigator.of(context).maybePop(),
              child: const Text('开始使用'),
            ),
          ),
        ],
      ),
      body: _content == null
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                horizontal: MediaQuery.sizeOf(context).width >= 700 ? 32 : 18,
                vertical: 24,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 780),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _TipCard(
                        icon: Icons.lightbulb_outline_rounded,
                        title: '官方资料归官方，这里只记你的心得与联系',
                        message: '每条知识点只要标题和领域就能保存；链接、心得/知识库、标签都可以以后再补。',
                      ),
                      const SizedBox(height: 22),
                      MarkdownView(data: _content!),
                      const SizedBox(height: 32),
                      Divider(color: AppTheme.hairline(context)),
                      const SizedBox(height: 14),
                      Text(
                        '教程随时可以在「设置与数据 → 入门教程」重新打开。',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: AppTheme.muted(context),
                        ),
                      ),
                      const SizedBox(height: 40),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}

class _TipCard extends StatelessWidget {
  const _TipCard({
    required this.icon,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.primary.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: theme.colorScheme.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleMedium?.copyWith(fontSize: 14),
                ),
                const SizedBox(height: 4),
                Text(
                  message,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppTheme.muted(context),
                    height: 1.6,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Opens the guide from anywhere.
Future<void> openGuide(BuildContext context) async {
  await Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => const GuidePage()));
}
