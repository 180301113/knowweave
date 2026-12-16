import 'package:material_ui/material_ui.dart';

import '../app_scope.dart';
import '../data/models.dart';
import 'library_filter.dart';
import 'theme.dart';
import 'widgets/common.dart';

class Sidebar extends StatefulWidget {
  const Sidebar({
    super.key,
    required this.data,
    required this.selection,
    required this.onSelectAll,
    required this.onSelectRecent,
    required this.onSelectDomain,
    required this.onSelectUnfiled,
    required this.onSelectTopic,
    required this.onOpenSettings,
    required this.onOpenGuide,
  });

  final SidebarData data;
  final LibrarySelection selection;
  final VoidCallback onSelectAll;
  final VoidCallback onSelectRecent;
  final ValueChanged<String> onSelectDomain;
  final ValueChanged<String> onSelectUnfiled;
  final void Function(String domainId, String topicId) onSelectTopic;
  final VoidCallback onOpenSettings;
  final VoidCallback onOpenGuide;

  @override
  State<Sidebar> createState() => _SidebarState();
}

class _SidebarState extends State<Sidebar> {
  final Set<String> _expanded = {};

  @override
  void initState() {
    super.initState();
    final domainId = widget.selection.domainId;
    if (domainId != null) _expanded.add(domainId);
  }

  @override
  void didUpdateWidget(Sidebar oldWidget) {
    super.didUpdateWidget(oldWidget);
    final domainId = widget.selection.domainId;
    if (domainId != null) _expanded.add(domainId);
  }

  void _toggle(String domainId) {
    setState(() {
      if (!_expanded.remove(domainId)) _expanded.add(domainId);
    });
  }

  Future<void> _newDomain() async {
    final name = await showNameDialog(
      context,
      title: '新建领域',
      hint: '例如：OpenUSD',
      confirmLabel: '创建',
    );
    if (name == null || !mounted) return;
    final repository = AppScope.of(context).repository;
    try {
      await repository.createDomain(name);
    } catch (error) {
      if (mounted) showToast(context, error.toString());
    }
  }

  Future<void> _renameDomain(DomainNode domain) async {
    final name = await showNameDialog(
      context,
      title: '重命名领域',
      initialValue: domain.name,
      confirmLabel: '保存',
    );
    if (name == null || !mounted) return;
    final repository = AppScope.of(context).repository;
    try {
      await repository.renameDomain(domain.id, name);
    } catch (error) {
      if (mounted) showToast(context, error.toString());
    }
  }

  Future<void> _moveDomain(DomainNode domain, int delta) async {
    final ids = widget.data.domains.map((item) => item.id).toList();
    final index = ids.indexOf(domain.id);
    final target = index + delta;
    if (index < 0 || target < 0 || target >= ids.length) return;
    ids.removeAt(index);
    ids.insert(target, domain.id);
    final repository = AppScope.of(context).repository;
    await repository.reorderDomains(ids);
  }

  Future<void> _deleteDomain(DomainNode domain) async {
    final others = widget.data.domains
        .where((item) => item.id != domain.id)
        .toList();
    if (others.isEmpty) {
      showToast(context, '至少保留一个领域');
      return;
    }
    var target = others.first.id;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setState) => AlertDialog(
          title: Text('删除领域「${domain.name}」'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                domain.entryCount == 0
                    ? '这个领域没有条目，删除后无法恢复。'
                    : '这个领域下的 ${domain.entryCount} 条知识点会先迁移到：',
              ),
              if (domain.entryCount > 0) ...[
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  initialValue: target,
                  items: [
                    for (final other in others)
                      DropdownMenuItem(
                        value: other.id,
                        child: Text(other.name),
                      ),
                  ],
                  onChanged: (value) {
                    if (value != null) setState(() => target = value);
                  },
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.error,
                foregroundColor: Theme.of(context).colorScheme.onError,
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('删除'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    final repository = AppScope.of(context).repository;
    try {
      await repository.deleteDomain(domain.id, migrateToDomainId: target);
      widget.onSelectAll();
    } catch (error) {
      if (mounted) showToast(context, error.toString());
    }
  }

  Future<void> _newTopic(DomainNode domain) async {
    final name = await showNameDialog(
      context,
      title: '新建主题',
      hint: '例如：USD 基础',
      confirmLabel: '创建',
    );
    if (name == null || !mounted) return;
    final repository = AppScope.of(context).repository;
    try {
      final topic = await repository.createTopic(domain.id, name);
      widget.onSelectTopic(domain.id, topic.id);
    } catch (error) {
      if (mounted) showToast(context, error.toString());
    }
  }

  Future<void> _renameTopic(DomainNode domain, TopicNode topic) async {
    final name = await showNameDialog(
      context,
      title: '重命名主题',
      initialValue: topic.name,
      confirmLabel: '保存',
    );
    if (name == null || !mounted) return;
    final repository = AppScope.of(context).repository;
    try {
      await repository.renameTopic(topic.id, name);
    } catch (error) {
      if (mounted) showToast(context, error.toString());
    }
  }

  Future<void> _deleteTopic(DomainNode domain, TopicNode topic) async {
    final confirmed = await showConfirmDialog(
      context,
      title: '删除主题？',
      message: '「${topic.name}」下的条目会变为未分类，不会被删除。',
      confirmLabel: '删除',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    final repository = AppScope.of(context).repository;
    await repository.deleteTopic(topic.id);
    if (mounted && widget.selection.topicId == topic.id) {
      widget.onSelectDomain(domain.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      color: AppTheme.sidebarBackground(context),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 22, 16, 16),
            child: Row(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF4B63E0), Color(0xFF6E8BFF)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: const Icon(
                    Icons.auto_stories_rounded,
                    size: 17,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'KnowHub',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontSize: 15,
                        letterSpacing: -0.2,
                      ),
                    ),
                    Text(
                      '个人学习库',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: AppTheme.muted(context),
                        fontSize: 10.5,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 12),
              children: [
                _NavTile(
                  icon: Icons.library_books_outlined,
                  label: '全部条目',
                  selected: widget.selection.isAll,
                  onTap: widget.onSelectAll,
                ),
                _NavTile(
                  icon: Icons.history_rounded,
                  label: '最近更新',
                  selected: widget.selection.isRecent,
                  onTap: widget.onSelectRecent,
                ),
                const SizedBox(height: 20),
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 0, 4, 6),
                  child: SectionLabel(
                    '领域',
                    trailing: IconButton(
                      tooltip: '新建领域',
                      onPressed: _newDomain,
                      visualDensity: VisualDensity.compact,
                      iconSize: 17,
                      color: AppTheme.muted(context),
                      icon: const Icon(Icons.add_rounded),
                    ),
                  ),
                ),
                for (final domain in widget.data.domains) ...[
                  _buildDomainTile(domain),
                  if (_expanded.contains(domain.id)) ..._buildTopics(domain),
                ],
                const SizedBox(height: 6),
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: TextButton.icon(
                    onPressed: _newDomain,
                    icon: const Icon(Icons.add_rounded, size: 16),
                    label: const Text('新建领域'),
                    style: TextButton.styleFrom(
                      foregroundColor: AppTheme.muted(context),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: AppTheme.hairline(context)),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
            child: Column(
              children: [
                _NavTile(
                  icon: Icons.menu_book_outlined,
                  label: '入门教程',
                  selected: false,
                  onTap: widget.onOpenGuide,
                ),
                const SizedBox(height: 2),
                _NavTile(
                  icon: Icons.settings_outlined,
                  label: '设置与数据',
                  selected: false,
                  onTap: widget.onOpenSettings,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDomainTile(DomainNode domain) {
    final theme = Theme.of(context);
    final selected =
        widget.selection.domainId == domain.id &&
        widget.selection.view != LibraryView.topic &&
        widget.selection.view != LibraryView.unfiled;
    final expanded = _expanded.contains(domain.id);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 1),
      child: Material(
        color: selected
            ? theme.colorScheme.primary.withValues(alpha: 0.085)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(9),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => widget.onSelectDomain(domain.id),
          hoverColor: AppTheme.softFill(context).withValues(alpha: 0.6),
          child: Padding(
            padding: const EdgeInsets.only(left: 2, right: 2),
            child: Row(
              children: [
                IconButton(
                  visualDensity: VisualDensity.compact,
                  iconSize: 16,
                  onPressed: () => _toggle(domain.id),
                  icon: Icon(
                    expanded
                        ? Icons.keyboard_arrow_down_rounded
                        : Icons.keyboard_arrow_right_rounded,
                    color: AppTheme.muted(context),
                  ),
                ),
                Icon(
                  Icons.folder_outlined,
                  size: 16,
                  color: selected
                      ? theme.colorScheme.primary
                      : AppTheme.muted(context),
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    domain.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      color: selected
                          ? theme.colorScheme.primary
                          : theme.colorScheme.onSurface,
                      fontSize: 13.5,
                    ),
                  ),
                ),
                Text(
                  '${domain.entryCount}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: AppTheme.muted(context),
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: '',
                  padding: EdgeInsets.zero,
                  iconSize: 16,
                  splashRadius: 14,
                  icon: Icon(
                    Icons.more_horiz_rounded,
                    color: AppTheme.muted(context).withValues(alpha: 0.7),
                  ),
                  onSelected: (value) {
                    switch (value) {
                      case 'topic':
                        _newTopic(domain);
                      case 'rename':
                        _renameDomain(domain);
                      case 'up':
                        _moveDomain(domain, -1);
                      case 'down':
                        _moveDomain(domain, 1);
                      case 'delete':
                        _deleteDomain(domain);
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'topic', child: Text('新建主题')),
                    PopupMenuItem(value: 'rename', child: Text('重命名')),
                    PopupMenuItem(value: 'up', child: Text('上移')),
                    PopupMenuItem(value: 'down', child: Text('下移')),
                    PopupMenuDivider(),
                    PopupMenuItem(
                      value: 'delete',
                      child: Text('删除领域', style: TextStyle(color: Colors.red)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildTopics(DomainNode domain) {
    final theme = Theme.of(context);
    final topics = widget.data.topicsOf(domain.id);
    final children = <Widget>[];

    children.add(
      _TopicTile(
        label: '未分类',
        count: domain.unfiledCount,
        selected:
            widget.selection.view == LibraryView.unfiled &&
            widget.selection.domainId == domain.id,
        icon: Icons.inbox_outlined,
        indent: 44,
        onTap: () => widget.onSelectUnfiled(domain.id),
      ),
    );

    for (final topic in topics) {
      children.add(
        _TopicTile(
          label: topic.name,
          count: topic.entryCount,
          selected:
              widget.selection.view == LibraryView.topic &&
              widget.selection.topicId == topic.id,
          icon: Icons.sell_outlined,
          indent: 44,
          onTap: () => widget.onSelectTopic(domain.id, topic.id),
          onMore: () async {
            final action = await showMenu<String>(
              context: context,
              position: const RelativeRect.fromLTRB(220, 0, 0, 0),
              items: const [
                PopupMenuItem(value: 'rename', child: Text('重命名')),
                PopupMenuItem(value: 'delete', child: Text('删除主题')),
              ],
            );
            if (action == 'rename') await _renameTopic(domain, topic);
            if (action == 'delete') await _deleteTopic(domain, topic);
          },
        ),
      );
    }

    children.add(
      Padding(
        padding: const EdgeInsets.only(left: 44, top: 2),
        child: TextButton.icon(
          onPressed: () => _newTopic(domain),
          icon: const Icon(Icons.add_rounded, size: 14),
          label: const Text('新建主题'),
          style: TextButton.styleFrom(
            foregroundColor: AppTheme.muted(context),
            textStyle: theme.textTheme.labelSmall,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ),
      ),
    );
    return children;
  }
}

class _NavTile extends StatelessWidget {
  const _NavTile({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: selected
          ? theme.colorScheme.primary.withValues(alpha: 0.085)
          : Colors.transparent,
      borderRadius: BorderRadius.circular(9),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        hoverColor: AppTheme.softFill(context).withValues(alpha: 0.6),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Icon(
                icon,
                size: 17,
                color: selected
                    ? theme.colorScheme.primary
                    : AppTheme.muted(context),
              ),
              const SizedBox(width: 10),
              Text(
                label,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontSize: 13.5,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: selected
                      ? theme.colorScheme.primary
                      : theme.colorScheme.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TopicTile extends StatelessWidget {
  const _TopicTile({
    required this.label,
    required this.count,
    required this.selected,
    required this.icon,
    required this.onTap,
    required this.indent,
    this.onMore,
  });

  final String label;
  final int count;
  final bool selected;
  final IconData icon;
  final VoidCallback onTap;
  final double indent;
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.only(left: indent - 30, right: 2, top: 1, bottom: 1),
      child: Material(
        color: selected
            ? theme.colorScheme.primary.withValues(alpha: 0.07)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          hoverColor: AppTheme.softFill(context).withValues(alpha: 0.55),
          child: Padding(
            padding: const EdgeInsets.only(left: 22, right: 6),
            child: Row(
              children: [
                Icon(
                  icon,
                  size: 14,
                  color: selected
                      ? theme.colorScheme.primary
                      : AppTheme.muted(context),
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontSize: 13,
                      color: selected
                          ? theme.colorScheme.primary
                          : AppTheme.muted(context).withValues(alpha: 0.9),
                    ),
                  ),
                ),
                Text(
                  '$count',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: AppTheme.muted(context),
                  ),
                ),
                if (onMore != null)
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    iconSize: 14,
                    onPressed: onMore,
                    icon: Icon(
                      Icons.more_horiz_rounded,
                      color: AppTheme.muted(context).withValues(alpha: 0.6),
                    ),
                  )
                else
                  const SizedBox(width: 32),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
