import 'package:material_ui/material_ui.dart';

import '../app_scope.dart';
import '../data/models.dart';
import 'library_filter.dart';
import 'theme.dart';
import 'widgets/common.dart';
import 'widgets/entry_list_tile.dart';

class EntryListPane extends StatefulWidget {
  const EntryListPane({
    super.key,
    required this.selection,
    required this.sidebar,
    required this.selectedEntryId,
    required this.onSelectEntry,
    required this.onNewEntry,
  });

  final LibrarySelection selection;
  final SidebarData sidebar;
  final String? selectedEntryId;
  final ValueChanged<String> onSelectEntry;
  final VoidCallback onNewEntry;

  @override
  State<EntryListPane> createState() => _EntryListPaneState();
}

class _EntryListPaneState extends State<EntryListPane> {
  final TextEditingController _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  String get _title {
    switch (widget.selection.view) {
      case LibraryView.all:
        return '全部条目';
      case LibraryView.recent:
        return '最近更新';
      case LibraryView.domain:
        final matches = widget.sidebar.domains
            .where((item) => item.id == widget.selection.domainId)
            .toList();
        return matches.isEmpty ? '领域' : matches.first.name;
      case LibraryView.unfiled:
        final matches = widget.sidebar.domains
            .where((item) => item.id == widget.selection.domainId)
            .toList();
        return matches.isEmpty ? '未分类' : '${matches.first.name} · 未分类';
      case LibraryView.topic:
        final matches = widget.sidebar.topics
            .where((item) => item.id == widget.selection.topicId)
            .toList();
        return matches.isEmpty ? '主题' : matches.first.name;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final repository = AppScope.of(context).repository;
    final selection = widget.selection;
    final stream = repository.watchEntries(
      domainId: selection.domainId,
      topicId: selection.topicId,
      unfiledOnly: selection.view == LibraryView.unfiled,
      query: _search.text,
    );

    return Container(
      color: AppTheme.listBackground(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 22, 14, 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleLarge?.copyWith(fontSize: 19),
                  ),
                ),
                FilledButton.tonalIcon(
                  onPressed: widget.onNewEntry,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('新建'),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: TextField(
              controller: _search,
              onChanged: (_) => setState(() {}),
              style: theme.textTheme.bodyMedium,
              decoration: InputDecoration(
                hintText: selection.isAll || selection.isRecent
                    ? '搜索标题、心得、链接'
                    : '在当前范围搜索',
                prefixIcon: const Icon(Icons.search_rounded, size: 19),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: '清空',
                        icon: const Icon(Icons.close_rounded, size: 16),
                        onPressed: () {
                          _search.clear();
                          setState(() {});
                        },
                      ),
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 11,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: StreamBuilder<List<EntryListItem>>(
              stream: stream,
              builder: (context, snapshot) {
                final entries = snapshot.data ?? const <EntryListItem>[];
                if (snapshot.connectionState == ConnectionState.waiting &&
                    entries.isEmpty) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (entries.isEmpty) {
                  return EmptyState(
                    icon: _search.text.isEmpty
                        ? Icons.article_outlined
                        : Icons.search_off_rounded,
                    title: _search.text.isEmpty ? '这里还没有条目' : '没有匹配的条目',
                    message: _search.text.isEmpty
                        ? '点右上角「新建」，把刚学到的记下来。'
                        : '换个关键词试试。',
                  );
                }
                return Scrollbar(
                  child: ListView.builder(
                    padding: const EdgeInsets.only(top: 2, bottom: 24),
                    itemCount: entries.length,
                    itemBuilder: (context, index) {
                      final entry = entries[index];
                      return EntryListTile(
                        item: entry,
                        selected: entry.id == widget.selectedEntryId,
                        onTap: () => widget.onSelectEntry(entry.id),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
