import 'package:material_ui/material_ui.dart';

import '../app_scope.dart';
import 'desktop_home.dart';
import 'guide_page.dart';
import 'mobile_home.dart';

/// Chooses the three-pane desktop layout or the mobile tab layout, and invites
/// first-time users into the guide.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key, this.openGuideOnStart = false});

  /// When true (launched with `--guide`), opens the guide right away.
  final bool openGuideOnStart;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  static const String _guideSeenKey = 'guide_seen';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _onReady());
  }

  Future<void> _onReady() async {
    if (widget.openGuideOnStart) {
      if (mounted) await openGuide(context);
      return;
    }
    await _maybeWelcome();
  }

  Future<void> _maybeWelcome() async {
    if (!mounted) return;
    final repository = AppScope.of(context).repository;
    final seen = await repository.getSetting(_guideSeenKey);
    if (seen != null || !mounted) return;
    await repository.setSetting(_guideSeenKey, '1');
    if (!mounted) return;

    final openTutorial = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final theme = Theme.of(dialogContext);
        return AlertDialog(
          title: const Text('欢迎使用 KnowHub'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '把学到的留下来：官方资料地址、你自己的心得，以及知识点之间的联系。',
                style: theme.textTheme.bodyMedium?.copyWith(height: 1.7),
              ),
              const SizedBox(height: 10),
              Text(
                '第一次使用？花五分钟看一下入门教程，知道记录、关联和跨设备搬运怎么用。',
                style: theme.textTheme.bodyMedium?.copyWith(height: 1.7),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('先逛逛'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('看教程'),
            ),
          ],
        );
      },
    );
    if (openTutorial == true && mounted) {
      await openGuide(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 1024) {
          return const DesktopHome();
        }
        return const MobileHome();
      },
    );
  }
}
