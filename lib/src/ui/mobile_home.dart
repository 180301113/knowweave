import 'package:material_ui/material_ui.dart';

import '../app_scope.dart';
import '../data/models.dart';
import 'entry_detail_page.dart';
import 'entry_editor_page.dart';
import 'settings_page.dart';
import 'theme.dart';
import 'widgets/common.dart';
import 'widgets/entry_list_tile.dart';

Future<void> openEntry(BuildContext context, String id) async {
  await Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => EntryDetailPage(entryId: id)));
}

Future<void> createEntry(BuildContext context, {String? domainId}) async {
  final id = await Navigator.of(context).push<String>(
    MaterialPageRoute(
      builder: (_) => EntryEditorPage(initialDomainId: domainId),
    ),
  );
  if (id != null && context.mounted) {
    await openEntry(context, id);
  }
}

void openSettings(BuildContext context) {
  Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => const SettingsPage()));
}

class MobileHome extends StatefulWidget {
  const MobileHome({super.key});

  @override
  State<MobileHome> createState() => _MobileHomeState();
}

class _MobileHomeState extends State<MobileHome> {
  int _index = 0;

  static const _titles = ['领域', '搜索', '最近'];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_titles[_index]),
        actions: [
          IconButton(
            tooltip: '设置与数据',
            onPressed: () => openSettings(context),
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
      body: IndexedStack(
        index: _index,
        children: const [_DomainsTab(), _SearchTab(), _RecentTab()],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (index) => setState(() => _index = index),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.folder_outlined),
            selectedIcon: Icon(Icons.folder_rounded),
            label: '领域',
          ),
          NavigationDestination(
            icon: Icon(Icons.search_rounded),
            selectedIcon: Icon(Icons.search_rounded),
            label: '搜索',
          ),
          NavigationDestination(
            icon: Icon(Icons.history_outlined),
            selectedIcon: Icon(Icons.history_rounded),
            label: '最近',
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: '新建知识点',
        onPressed: () => createEntry(context),
        child: const Icon(Icons.edit_note_rounded),
      ),
    );
  }
}

class _DomainsTab extends StatelessWidget {
  const _DomainsTab();

  Future<void> _newDomain(BuildContext context) async {
    final name = await showNameDialog(
      context,
      title: '新建领域',
      hint: '例如：OpenUSD',
      confirmLabel: '创建',
    );
    if (name == null || !context.mounted) return;
    final repository = AppScope.of(context).repository;
    try {
      await repository.createDomain(name);
    } catch (error) {
      if (context.mounted) showToast(context, error.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final repository = AppScope.of(context).repository;
    return StreamBuilder<SidebarData>(
      stream: repository.watchSidebar(),
      builder: (context, snapshot) {
        final data = snapshot.data;
        if (data == null) {
          return const Center(child: CircularProgressIndicator());
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 2, bottom: 12),
              child: Text(
                '把学到的知识按领域收好。',
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(color: AppTheme.muted(context)),
              ),
            ),
            for (final domain in data.domains) ...[
              _DomainCard(
                domain: domain,
                topicCount: data.topicsOf(domain.id).length,
                onTap: () async {
                  await Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => DomainPage(
                        domainId: domain.id,
                        initialName: domain.name,
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 10),
            ],
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => _newDomain(context),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('新建领域'),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 15),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _DomainCard extends StatelessWidget {
  const _DomainCard({
    required this.domain,
    required this.topicCount,
    required this.onTap,
  });

  final DomainNode domain;
  final int topicCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 15, 12, 15),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.folder_rounded,
                  size: 20,
                  color: theme.colorScheme.primary,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      domain.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${domain.entryCount} 条知识点 · $topicCount 个主题',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: AppTheme.muted(context),
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: AppTheme.muted(context)),
            ],
          ),
        ),
      ),
    );
  }
}

class _SearchTab extends StatefulWidget {
  const _SearchTab();

  @override
  State<_SearchTab> createState() => _SearchTabState();
}

class _SearchTabState extends State<_SearchTab> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final repository = AppScope.of(context).repository;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
          child: TextField(
            controller: _controller,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: '搜索标题、心得、链接',
              prefixIcon: const Icon(Icons.search_rounded, size: 20),
              suffixIcon: _controller.text.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.close_rounded, size: 17),
                      onPressed: () {
                        _controller.clear();
                        setState(() {});
                      },
                    ),
            ),
          ),
        ),
        Expanded(
          child: StreamBuilder<List<EntryListItem>>(
            stream: repository.watchEntries(query: _controller.text),
            builder: (context, snapshot) {
              final entries = snapshot.data ?? const <EntryListItem>[];
              if (snapshot.connectionState == ConnectionState.waiting &&
                  entries.isEmpty) {
                return const Center(child: CircularProgressIndicator());
              }
              if (entries.isEmpty) {
                return EmptyState(
                  icon: _controller.text.isEmpty
                      ? Icons.manage_search_rounded
                      : Icons.search_off_rounded,
                  title: _controller.text.isEmpty ? '输入关键词开始搜索' : '没有匹配的条目',
                  message: '会搜索标题、心得正文和资料链接。',
                );
              }
              return ListView.builder(
                padding: const EdgeInsets.only(bottom: 100),
                itemCount: entries.length,
                itemBuilder: (context, index) => EntryListTile(
                  item: entries[index],
                  selected: false,
                  onTap: () => openEntry(context, entries[index].id),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _RecentTab extends StatelessWidget {
  const _RecentTab();

  @override
  Widget build(BuildContext context) {
    final repository = AppScope.of(context).repository;
    return StreamBuilder<List<EntryListItem>>(
      stream: repository.watchEntries(limit: 120),
      builder: (context, snapshot) {
        final entries = snapshot.data ?? const <EntryListItem>[];
        if (snapshot.connectionState == ConnectionState.waiting &&
            entries.isEmpty) {
          return const Center(child: CircularProgressIndicator());
        }
        if (entries.isEmpty) {
          return const EmptyState(
            icon: Icons.history_rounded,
            title: '还没有记录',
            message: '点右下角开始记下第一条知识点。',
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.only(top: 6, bottom: 100),
          itemCount: entries.length,
          itemBuilder: (context, index) {
            final item = entries[index];
            return EntryListTile(
              item: item,
              selected: false,
              onTap: () => openEntry(context, item.id),
            );
          },
        );
      },
    );
  }
}

class DomainPage extends StatefulWidget {
  const DomainPage({
    super.key,
    required this.domainId,
    required this.initialName,
  });

  final String domainId;
  final String initialName;

  @override
  State<DomainPage> createState() => _DomainPageState();
}

class _DomainPageState extends State<DomainPage> {
  String? _topicId;
  bool _unfiledOnly = false;

  Future<void> _renameDomain(SidebarData data) async {
    final name = await showNameDialog(
      context,
      title: '重命名领域',
      initialValue: widget.initialName,
      confirmLabel: '保存',
    );
    if (name == null || !mounted) return;
    final repository = AppScope.of(context).repository;
    try {
      await repository.renameDomain(widget.domainId, name);
    } catch (error) {
      if (mounted) showToast(context, error.toString());
    }
  }

  Future<void> _deleteDomain(SidebarData data) async {
    final others = data.domains
        .where((item) => item.id != widget.domainId)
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
          title: Text('删除领域「${widget.initialName}」'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('这个领域下的知识点会迁移到：'),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                initialValue: target,
                items: [
                  for (final other in others)
                    DropdownMenuItem(value: other.id, child: Text(other.name)),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => target = value);
                },
              ),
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
              child: const Text('迁移并删除'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    final repository = AppScope.of(context).repository;
    try {
      await repository.deleteDomain(widget.domainId, migrateToDomainId: target);
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (mounted) showToast(context, error.toString());
    }
  }

  Future<void> _newTopic() async {
    final name = await showNameDialog(
      context,
      title: '新建主题',
      hint: '例如：USD 基础',
      confirmLabel: '创建',
    );
    if (name == null || !mounted) return;
    final repository = AppScope.of(context).repository;
    try {
      await repository.createTopic(widget.domainId, name);
    } catch (error) {
      if (mounted) showToast(context, error.toString());
    }
  }

  Future<void> _manageTopics() async {
    final repository = AppScope.of(context).repository;
    var topics = await repository.topicsOf(widget.domainId);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          Future<void> refresh() async {
            topics = await repository.topicsOf(widget.domainId);
            if (dialogContext.mounted) setDialogState(() {});
            if (mounted) setState(() {});
          }

          return AlertDialog(
            title: const Text('管理主题'),
            content: SizedBox(
              width: 420,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (topics.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Text(
                        '还没有主题。',
                        style: Theme.of(context).textTheme.bodyMedium
                            ?.copyWith(color: AppTheme.muted(context)),
                      ),
                    )
                  else
                    Flexible(
                      child: ListView(
                        shrinkWrap: true,
                        children: [
                          for (final topic in topics)
                            ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              title: Text(topic.name),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    tooltip: '重命名',
                                    iconSize: 18,
                                    onPressed: () async {
                                      final name = await showNameDialog(
                                        context,
                                        title: '重命名主题',
                                        initialValue: topic.name,
                                        confirmLabel: '保存',
                                      );
                                      if (name == null) return;
                                      try {
                                        await repository.renameTopic(
                                          topic.id,
                                          name,
                                        );
                                        await refresh();
                                      } catch (error) {
                                        if (dialogContext.mounted) {
                                          showToast(
                                            dialogContext,
                                            error.toString(),
                                          );
                                        }
                                      }
                                    },
                                    icon: const Icon(Icons.edit_outlined),
                                  ),
                                  IconButton(
                                    tooltip: '删除',
                                    iconSize: 18,
                                    onPressed: () async {
                                      final ok = await showConfirmDialog(
                                        dialogContext,
                                        title: '删除主题？',
                                        message: '「${topic.name}」下的条目会变为未分类。',
                                        confirmLabel: '删除',
                                        destructive: true,
                                      );
                                      if (!ok) return;
                                      await repository.deleteTopic(topic.id);
                                      if (_topicId == topic.id) {
                                        _topicId = null;
                                      }
                                      await refresh();
                                    },
                                    icon: const Icon(
                                      Icons.delete_outline_rounded,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () async {
                        final name = await showNameDialog(
                          context,
                          title: '新建主题',
                          hint: '例如：USD 基础',
                          confirmLabel: '创建',
                        );
                        if (name == null) return;
                        try {
                          await repository.createTopic(widget.domainId, name);
                          await refresh();
                        } catch (error) {
                          if (dialogContext.mounted) {
                            showToast(dialogContext, error.toString());
                          }
                        }
                      },
                      icon: const Icon(Icons.add_rounded, size: 17),
                      label: const Text('新建主题'),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('关闭'),
              ),
            ],
          );
        },
      ),
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final repository = AppScope.of(context).repository;
    return StreamBuilder<SidebarData>(
      stream: repository.watchSidebar(),
      builder: (context, sidebarSnapshot) {
        final data = sidebarSnapshot.data;
        final domain = data?.domains
            .where((item) => item.id == widget.domainId)
            .toList();
        final domainName = (domain == null || domain.isEmpty)
            ? widget.initialName
            : domain.first.name;
        final topics = data?.topicsOf(widget.domainId) ?? const <TopicNode>[];

        return Scaffold(
          appBar: AppBar(
            title: Text(domainName),
            actions: [
              PopupMenuButton<String>(
                tooltip: '领域操作',
                onSelected: (value) async {
                  switch (value) {
                    case 'topic':
                      await _newTopic();
                    case 'manage':
                      await _manageTopics();
                    case 'rename':
                      if (data != null) await _renameDomain(data);
                    case 'delete':
                      if (data != null) await _deleteDomain(data);
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'topic', child: Text('新建主题')),
                  PopupMenuItem(value: 'manage', child: Text('管理主题')),
                  PopupMenuItem(value: 'rename', child: Text('重命名领域')),
                  PopupMenuItem(value: 'delete', child: Text('删除领域')),
                ],
              ),
            ],
          ),
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
                child: Row(
                  children: [
                    _FilterChip(
                      label: '全部',
                      selected: _topicId == null && !_unfiledOnly,
                      onTap: () => setState(() {
                        _topicId = null;
                        _unfiledOnly = false;
                      }),
                    ),
                    const SizedBox(width: 8),
                    _FilterChip(
                      label: '未分类',
                      selected: _unfiledOnly,
                      onTap: () => setState(() {
                        _topicId = null;
                        _unfiledOnly = true;
                      }),
                    ),
                    for (final topic in topics) ...[
                      const SizedBox(width: 8),
                      _FilterChip(
                        label: '${topic.name} ${topic.entryCount}',
                        selected: _topicId == topic.id,
                        onTap: () => setState(() {
                          _topicId = topic.id;
                          _unfiledOnly = false;
                        }),
                      ),
                    ],
                  ],
                ),
              ),
              Expanded(
                child: StreamBuilder<List<EntryListItem>>(
                  stream: repository.watchEntries(
                    domainId: widget.domainId,
                    topicId: _topicId,
                    unfiledOnly: _unfiledOnly,
                  ),
                  builder: (context, snapshot) {
                    final entries = snapshot.data ?? const <EntryListItem>[];
                    if (snapshot.connectionState == ConnectionState.waiting &&
                        entries.isEmpty) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    if (entries.isEmpty) {
                      return const EmptyState(
                        icon: Icons.article_outlined,
                        title: '这里还没有条目',
                        message: '点右下角，记下刚学到的内容。',
                      );
                    }
                    return ListView.builder(
                      padding: const EdgeInsets.only(bottom: 100),
                      itemCount: entries.length,
                      itemBuilder: (context, index) => EntryListTile(
                        item: entries[index],
                        selected: false,
                        showDomain: false,
                        onTap: () => openEntry(context, entries[index].id),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton(
            tooltip: '新建知识点',
            onPressed: () => createEntry(context, domainId: widget.domainId),
            child: const Icon(Icons.edit_note_rounded),
          ),
        );
      },
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: selected
          ? theme.colorScheme.primary.withValues(alpha: 0.1)
          : AppTheme.softFill(context),
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: selected
                  ? theme.colorScheme.primary
                  : theme.colorScheme.onSurface.withValues(alpha: 0.7),
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}
