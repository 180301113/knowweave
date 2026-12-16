import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../app_scope.dart';
import '../backup/backup_service.dart';
import '../data/models.dart';
import 'guide_page.dart';
import 'theme.dart';
import 'widgets/common.dart';
import 'widgets/relative_time.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  bool _exporting = false;
  bool _importing = false;

  Future<void> _export() async {
    if (_exporting) return;
    setState(() => _exporting = true);
    final scope = AppScope.of(context);
    try {
      final bytes = await scope.backup.exportBytes();
      if (!mounted) return;
      final name = 'KnowHub-知识库-${formatFileStamp(DateTime.now())}.khub';
      final uri = await FilePicker.saveFile(
        dialogTitle: '保存知识库文件',
        fileName: name,
        bytes: bytes,
        mimeType: 'application/octet-stream',
      );
      if (!mounted) return;
      showToast(context, uri == null ? '已取消导出' : '已导出：$name');
    } catch (error) {
      if (mounted) showToast(context, '导出失败：$error');
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _import() async {
    if (_importing) return;
    final picked = await FilePicker.pickFile(
      dialogTitle: '选择 KnowHub 知识库文件',
      type: FileType.any,
    );
    if (picked == null) return;

    Uint8List bytes;
    try {
      bytes = await picked.readAsBytes();
    } catch (error) {
      if (mounted) showToast(context, '读取文件失败：$error');
      return;
    }
    if (!mounted) return;

    final mode = await _chooseImportMode();
    if (mode == null || !mounted) return;

    setState(() => _importing = true);
    final scope = AppScope.of(context);
    try {
      final stats = await scope.backup.importBytes(bytes, mode: mode);
      if (!mounted) return;
      setState(() => _importing = false);
      await _showStats(stats, overwrite: mode == ImportMode.overwrite);
    } catch (error) {
      if (!mounted) return;
      setState(() => _importing = false);
      showToast(context, '导入失败：$error');
    }
  }

  Future<ImportMode?> _chooseImportMode() {
    final theme = Theme.of(context);
    return showDialog<ImportMode>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('如何导入？'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _ModeOption(
              icon: Icons.call_merge_rounded,
              title: '合并导入（推荐）',
              description: '按修改时间合并，保留本地较新的内容；不会清空现有知识库。',
              accent: theme.colorScheme.primary,
              onTap: () => Navigator.of(dialogContext).pop(ImportMode.merge),
            ),
            const SizedBox(height: 10),
            _ModeOption(
              icon: Icons.restore_page_outlined,
              title: '覆盖导入',
              description: '清空本机知识库后整体替换。导入前会自动导出一份本地备份。',
              accent: theme.colorScheme.error,
              onTap: () =>
                  Navigator.of(dialogContext).pop(ImportMode.overwrite),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('取消'),
          ),
        ],
      ),
    );
  }

  Future<void> _showStats(ImportStats stats, {required bool overwrite}) {
    final rows = <(String, int)>[
      ('新增条目', stats.entriesAdded),
      ('更新条目', stats.entriesUpdated),
      ('跳过（本地较新）', stats.entriesSkipped),
      ('新增领域', stats.domainsAdded),
      ('新增主题', stats.topicsAdded),
      ('新增关联', stats.linksAdded),
      ('新增图片', stats.attachmentsAdded),
    ];
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('导入完成'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (overwrite)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  '原数据已自动备份。',
                  style: Theme.of(dialogContext).textTheme.bodySmall
                      ?.copyWith(color: AppTheme.muted(dialogContext)),
                ),
              ),
            for (final row in rows)
              if (row.$2 > 0)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    children: [
                      Expanded(child: Text(row.$1)),
                      Text(
                        '${row.$2}',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('知道了'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scope = AppScope.of(context);
    return Stack(
      children: [
        Scaffold(
          appBar: AppBar(title: const Text('设置与数据')),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 48),
                children: [
                  _Section(
                    title: '外观',
                    child: ValueListenableBuilder<ThemeMode>(
                      valueListenable: scope.themeMode,
                      builder: (context, mode, _) => SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: SegmentedButton<ThemeMode>(
                          showSelectedIcon: false,
                          segments: const [
                            ButtonSegment(
                              value: ThemeMode.system,
                              icon: Icon(Icons.brightness_auto_outlined),
                              label: Text('跟随系统'),
                            ),
                            ButtonSegment(
                              value: ThemeMode.light,
                              icon: Icon(Icons.light_mode_outlined),
                              label: Text('浅色'),
                            ),
                            ButtonSegment(
                              value: ThemeMode.dark,
                              icon: Icon(Icons.dark_mode_outlined),
                              label: Text('深色'),
                            ),
                          ],
                          selected: {mode},
                          onSelectionChanged: (values) async {
                            final next = values.first;
                            scope.themeMode.value = next;
                            await scope.repository.setSetting(
                              'theme_mode',
                              switch (next) {
                                ThemeMode.light => 'light',
                                ThemeMode.dark => 'dark',
                                ThemeMode.system => 'system',
                              },
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  _Section(
                    title: '数据',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '知识库完全保存在本机，不需要联网。导出得到的 .khub 文件包含全部条目、心得和图片，'
                          '可以通过 USB、网盘或聊天工具传到手机或另一台电脑再导入。',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: AppTheme.muted(context),
                            height: 1.7,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Wrap(
                          spacing: 12,
                          runSpacing: 10,
                          children: [
                            FilledButton.icon(
                              onPressed: _exporting ? null : _export,
                              icon: _exporting
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(
                                      Icons.ios_share_rounded,
                                      size: 18,
                                    ),
                              label: const Text('导出知识库'),
                            ),
                            OutlinedButton.icon(
                              onPressed: _importing ? null : _import,
                              icon: const Icon(
                                Icons.file_download_outlined,
                                size: 18,
                              ),
                              label: const Text('导入知识库'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Text(
                          '合并导入时：同一条目按修改时间取较新的一方；同名领域、主题会合并；'
                          '覆盖导入前会自动把当前数据备份到应用数据目录。',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: AppTheme.muted(context),
                            height: 1.6,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  _Section(
                    title: '帮助',
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('入门教程', style: theme.textTheme.titleMedium),
                              const SizedBox(height: 3),
                              Text(
                                '五分钟了解怎么记录、怎么关联、怎么带到手机上。',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: AppTheme.muted(context),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        OutlinedButton.icon(
                          onPressed: () => openGuide(context),
                          icon: const Icon(Icons.menu_book_outlined, size: 18),
                          label: const Text('打开'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  _Section(
                    title: '关于',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [
                                    Color(0xFF4B63E0),
                                    Color(0xFF6E8BFF),
                                  ],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                                borderRadius: BorderRadius.circular(11),
                              ),
                              child: const Icon(
                                Icons.auto_stories_rounded,
                                size: 20,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'KnowHub',
                                  style: theme.textTheme.titleMedium,
                                ),
                                Text(
                                  '版本 1.0.0 · 本地优先',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: AppTheme.muted(context),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(
                          '官方的归官方，这里只记录你的心得与知识之间的联系。',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: AppTheme.muted(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (_importing)
          Positioned.fill(
            child: ColoredBox(
              color: Colors.black.withValues(alpha: 0.35),
              child: Center(
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 28,
                      vertical: 22,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: const [
                        SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2.5),
                        ),
                        SizedBox(width: 16),
                        Text('正在导入知识库…'),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: theme.textTheme.labelSmall?.copyWith(
            color: AppTheme.muted(context),
            letterSpacing: 1.1,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 10),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: theme.colorScheme.outlineVariant),
          ),
          child: child,
        ),
      ],
    );
  }
}

class _ModeOption extends StatelessWidget {
  const _ModeOption({
    required this.icon,
    required this.title,
    required this.description,
    required this.accent,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String description;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: AppTheme.softFill(context),
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 20, color: accent),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: theme.textTheme.titleMedium),
                    const SizedBox(height: 3),
                    Text(
                      description,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppTheme.muted(context),
                        height: 1.55,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
