import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_scope.dart';
import '../core/references.dart';
import '../data/models.dart';
import 'entry_editor_page.dart';
import 'theme.dart';
import 'widgets/attachment_grid.dart';
import 'widgets/common.dart';
import 'widgets/markdown_view.dart';
import 'widgets/relative_time.dart';

class EntryDetailPanel extends StatelessWidget {
  const EntryDetailPanel({
    super.key,
    required this.entry,
    this.onEdit,
    this.onDelete,
    required this.onOpenEntry,
    this.onChanged,
    this.padding = const EdgeInsets.fromLTRB(36, 30, 36, 48),
  });

  final EntryDetailData entry;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  /// Called after a non-destructive metadata change (e.g. moving a topic).
  final VoidCallback? onChanged;
  final ValueChanged<String> onOpenEntry;
  final EdgeInsets padding;

  Future<void> _moveToTopic(BuildContext context) async {
    final repository = AppScope.of(context).repository;
    final topics = await repository.topicsOf(entry.domainId);
    if (!context.mounted) return;
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        final theme = Theme.of(dialogContext);
        return SimpleDialog(
          title: const Text('移动到主题'),
          children: [
            for (final topic in topics)
              SimpleDialogOption(
                onPressed: () => Navigator.of(dialogContext).pop(topic.id),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Icon(
                        Icons.sell_outlined,
                        size: 17,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 10),
                      Expanded(child: Text(topic.name)),
                    ],
                  ),
                ),
              ),
            SimpleDialogOption(
              onPressed: () => Navigator.of(dialogContext).pop('__none__'),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Icon(
                      Icons.inbox_outlined,
                      size: 17,
                      color: AppTheme.muted(dialogContext),
                    ),
                    const SizedBox(width: 10),
                    const Text('未分类'),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
    if (result == null) return;
    await repository.moveEntryToTopic(
      entry.id,
      result == '__none__' ? null : result,
    );
    onChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final unresolved = extractReferenceTitles(entry.notes)
        .where(
          (title) =>
              !entry.outgoingLinks.any((related) => related.title == title),
        )
        .toList();
    return SingleChildScrollView(
      padding: padding,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: SelectableText(
                      entry.title,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontSize: 26,
                        height: 1.35,
                      ),
                    ),
                  ),
                  if (onEdit != null)
                    Padding(
                      padding: const EdgeInsets.only(left: 16),
                      child: FilledButton.tonalIcon(
                        onPressed: onEdit,
                        icon: const Icon(Icons.edit_outlined, size: 17),
                        label: const Text('编辑'),
                      ),
                    ),
                  if (onDelete != null)
                    PopupMenuButton<String>(
                      tooltip: '更多',
                      onSelected: (value) async {
                        if (value == 'move') {
                          await _moveToTopic(context);
                          return;
                        }
                        if (value != 'delete') return;
                        final confirmed = await showConfirmDialog(
                          context,
                          title: '删除知识点？',
                          message: '「${entry.title}」将不再出现在列表和搜索中。',
                          confirmLabel: '删除',
                          destructive: true,
                        );
                        if (confirmed) onDelete?.call();
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(
                          value: 'move',
                          child: Row(
                            children: [
                              Icon(Icons.drive_file_move_outline, size: 18),
                              SizedBox(width: 10),
                              Text('移动到主题'),
                            ],
                          ),
                        ),
                        PopupMenuDivider(),
                        PopupMenuItem(
                          value: 'delete',
                          child: Row(
                            children: [
                              Icon(Icons.delete_outline_rounded, size: 18),
                              SizedBox(width: 10),
                              Text('删除'),
                            ],
                          ),
                        ),
                      ],
                      icon: Icon(
                        Icons.more_horiz_rounded,
                        color: AppTheme.muted(context),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SoftChip(
                    label: entry.domainName,
                    icon: Icons.folder_outlined,
                  ),
                  if (entry.topicName != null)
                    SoftChip(
                      label: entry.topicName!,
                      icon: Icons.label_outline_rounded,
                    ),
                  for (final tag in entry.tags)
                    SoftChip(label: '#$tag', highlighted: true),
                  Text(
                    '更新于 ${formatRelativeTime(entry.updatedAt)}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: AppTheme.muted(context),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 26),
              if (entry.sourceLinks.isNotEmpty) ...[
                _Section(
                  title: '官方资料',
                  child: Column(
                    children: [
                      for (final link in entry.sourceLinks)
                        _SourceLinkTile(link: link),
                    ],
                  ),
                ),
                const SizedBox(height: 26),
              ],
              _Section(
                title: '心得/知识库',
                child: entry.notes.trim().isEmpty
                    ? Text(
                        '还没有写下内容。',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: AppTheme.muted(context),
                        ),
                      )
                    : MarkdownView(
                        data: entry.notes,
                        onOpenReference: (title) {
                          RelatedEntry? match;
                          for (final related in entry.outgoingLinks) {
                            if (related.title == title) {
                              match = related;
                              break;
                            }
                          }
                          if (match == null) {
                            showToast(context, '找不到引用：$title');
                            return;
                          }
                          onOpenEntry(match.id);
                        },
                      ),
              ),
              if (unresolved.isNotEmpty) ...[
                const SizedBox(height: 18),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppTheme.softFill(context),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.link_off_rounded,
                            size: 15,
                            color: AppTheme.muted(context),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '未解析的引用',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: AppTheme.muted(context),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final title in unresolved)
                            SoftChip(label: '[[$title]]', onTap: onEdit),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '目标条目标题不唯一或已被删除。点击引用可打开编辑器修正。',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: AppTheme.muted(context),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (entry.attachments.isNotEmpty) ...[
                const SizedBox(height: 28),
                _Section(
                  title: '图片',
                  child: AttachmentGrid(attachments: entry.attachments),
                ),
              ],
              if (entry.outgoingLinks.isNotEmpty ||
                  entry.incomingLinks.isNotEmpty) ...[
                const SizedBox(height: 28),
                _Section(
                  title: '相关知识点',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (entry.outgoingLinks.isNotEmpty) ...[
                        _RelatedGroup(
                          label: '引用了',
                          entries: entry.outgoingLinks,
                          onTap: onOpenEntry,
                        ),
                      ],
                      if (entry.incomingLinks.isNotEmpty) ...[
                        if (entry.outgoingLinks.isNotEmpty)
                          const SizedBox(height: 12),
                        _RelatedGroup(
                          label: '被引用',
                          entries: entry.incomingLinks,
                          onTap: onOpenEntry,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 40),
              Divider(color: AppTheme.hairline(context)),
              const SizedBox(height: 12),
              Text(
                '创建于 ${formatFullTime(entry.createdAt)} · 更新于 ${formatFullTime(entry.updatedAt)}',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: AppTheme.muted(context),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: AppTheme.muted(context),
            letterSpacing: 1.2,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 12),
        child,
      ],
    );
  }
}

class _SourceLinkTile extends StatelessWidget {
  const _SourceLinkTile({required this.link});

  final SourceLink link;

  Future<void> _open(BuildContext context) async {
    final raw = link.url.trim();
    if (raw.isEmpty) return;
    var uri = Uri.tryParse(raw);
    if (uri == null) {
      showToast(context, '链接格式不正确');
      return;
    }
    if (!uri.hasScheme) {
      uri = Uri.tryParse('https://$raw');
      if (uri == null) return;
    }
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) {
      showToast(context, '无法打开链接');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final title = link.label.trim().isEmpty ? link.url : link.label;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: AppTheme.softFill(context),
        borderRadius: BorderRadius.circular(10),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _open(context),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Icon(
                  Icons.link_rounded,
                  size: 17,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.primary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      if (link.label.trim().isNotEmpty)
                        Text(
                          link.url,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: AppTheme.muted(context),
                          ),
                        ),
                    ],
                  ),
                ),
                Icon(
                  Icons.open_in_new_rounded,
                  size: 15,
                  color: AppTheme.muted(context),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RelatedGroup extends StatelessWidget {
  const _RelatedGroup({
    required this.label,
    required this.entries,
    required this.onTap,
  });

  final String label;
  final List<RelatedEntry> entries;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          '$label：',
          style: theme.textTheme.bodySmall?.copyWith(
            color: AppTheme.muted(context),
          ),
        ),
        for (final entry in entries)
          SoftChip(
            label: entry.title,
            icon: Icons.arrow_outward_rounded,
            onTap: () => onTap(entry.id),
          ),
      ],
    );
  }
}

class EntryDetailPage extends StatefulWidget {
  const EntryDetailPage({super.key, required this.entryId});

  final String entryId;

  @override
  State<EntryDetailPage> createState() => _EntryDetailPageState();
}

class _EntryDetailPageState extends State<EntryDetailPage> {
  EntryDetailData? _entry;
  bool _loading = true;
  bool _deleted = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load();
    });
  }

  Future<void> _load() async {
    final repository = AppScope.of(context).repository;
    final entry = await repository.loadEntry(widget.entryId);
    if (!mounted) return;
    setState(() {
      _entry = entry;
      _loading = false;
    });
  }

  Future<void> _edit() async {
    final result = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => EntryEditorPage(entryId: widget.entryId),
      ),
    );
    if (result != null) {
      await _load();
    }
  }

  Future<void> _delete() async {
    final repository = AppScope.of(context).repository;
    await repository.deleteEntry(widget.entryId);
    if (!mounted) return;
    _deleted = true;
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final entry = _entry;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          entry == null ? '知识点' : entry.domainName,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        actions: [
          if (entry != null)
            IconButton(
              tooltip: '编辑',
              onPressed: _edit,
              icon: const Icon(Icons.edit_outlined),
            ),
          if (entry != null)
            IconButton(
              tooltip: '删除',
              onPressed: () async {
                final confirmed = await showConfirmDialog(
                  context,
                  title: '删除知识点？',
                  message: '「${entry.title}」将不再出现在列表和搜索中。',
                  confirmLabel: '删除',
                  destructive: true,
                );
                if (confirmed) await _delete();
              },
              icon: const Icon(Icons.delete_outline_rounded),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : entry == null
          ? const EmptyState(
              icon: Icons.article_outlined,
              title: '知识点不存在',
              message: '它可能已经被删除。',
            )
          : EntryDetailPanel(
              entry: entry,
              onEdit: _edit,
              onDelete: _delete,
              onChanged: _load,
              onOpenEntry: (id) async {
                await Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => EntryDetailPage(entryId: id),
                  ),
                );
                if (mounted && !_deleted) await _load();
              },
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 48),
            ),
    );
  }
}
