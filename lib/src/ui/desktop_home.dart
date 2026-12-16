import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app_scope.dart';
import '../data/models.dart';
import 'entry_detail_page.dart';
import 'entry_editor_page.dart';
import 'entry_list_pane.dart';
import 'guide_page.dart';
import 'library_filter.dart';
import 'settings_page.dart';
import 'sidebar.dart';
import 'theme.dart';
import 'widgets/common.dart';

class DesktopHome extends StatefulWidget {
  const DesktopHome({super.key});

  @override
  State<DesktopHome> createState() => _DesktopHomeState();
}

class _DesktopHomeState extends State<DesktopHome> {
  LibrarySelection _selection = const LibrarySelection.all();
  String? _selectedEntryId;
  EntryDetailData? _detail;
  bool _loadingDetail = false;
  int _detailRequest = 0;

  void _setSelection(LibrarySelection selection) {
    setState(() {
      _selection = selection;
      _selectedEntryId = null;
      _detail = null;
    });
  }

  Future<void> _openEntry(String id) async {
    final request = ++_detailRequest;
    setState(() {
      _selectedEntryId = id;
      _loadingDetail = true;
      _detail = null;
    });
    final repository = AppScope.of(context).repository;
    final detail = await repository.loadEntry(id);
    if (!mounted || request != _detailRequest) return;
    setState(() {
      _detail = detail;
      _loadingDetail = false;
    });
  }

  Future<void> _newEntry() async {
    final result = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => EntryEditorPage(initialDomainId: _selection.domainId),
      ),
    );
    if (result != null) {
      await _openEntry(result);
    }
  }

  Future<void> _editSelected() async {
    final id = _selectedEntryId;
    if (id == null) return;
    final result = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => EntryEditorPage(entryId: id)),
    );
    if (result != null) {
      await _openEntry(result);
    }
  }

  Future<void> _deleteSelected() async {
    final id = _selectedEntryId;
    if (id == null) return;
    final repository = AppScope.of(context).repository;
    await repository.deleteEntry(id);
    if (!mounted) return;
    setState(() {
      _selectedEntryId = null;
      _detail = null;
    });
    showToast(context, '已删除');
  }

  void _openSettings() {
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const SettingsPage()));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final repository = AppScope.of(context).repository;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyN, control: true):
            _newEntry,
      },
      child: Focus(
        autofocus: true,
        child: StreamBuilder<SidebarData>(
          stream: repository.watchSidebar(),
          builder: (context, snapshot) {
            final sidebar = snapshot.data ?? const SidebarData();
            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 268,
                  child: Sidebar(
                    data: sidebar,
                    selection: _selection,
                    onSelectAll: () =>
                        _setSelection(const LibrarySelection.all()),
                    onSelectRecent: () =>
                        _setSelection(const LibrarySelection.recent()),
                    onSelectDomain: (id) =>
                        _setSelection(LibrarySelection.domain(id)),
                    onSelectUnfiled: (id) =>
                        _setSelection(LibrarySelection.unfiled(id)),
                    onSelectTopic: (domainId, topicId) => _setSelection(
                      LibrarySelection.topic(domainId, topicId),
                    ),
                    onOpenSettings: _openSettings,
                    onOpenGuide: () => openGuide(context),
                  ),
                ),
                VerticalDivider(width: 1, color: AppTheme.hairline(context)),
                SizedBox(
                  width: 360,
                  child: EntryListPane(
                    selection: _selection,
                    sidebar: sidebar,
                    selectedEntryId: _selectedEntryId,
                    onSelectEntry: _openEntry,
                    onNewEntry: _newEntry,
                  ),
                ),
                VerticalDivider(width: 1, color: AppTheme.hairline(context)),
                Expanded(
                  child: Container(
                    color: theme.colorScheme.surface,
                    child: _buildDetail(theme),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildDetail(ThemeData theme) {
    if (_selectedEntryId == null) {
      return EmptyState(
        icon: Icons.auto_stories_outlined,
        title: '把学到的留下来',
        message: '从左侧选择一个领域，或新建一条知识点。\n官方的归官方，这里只记你的心得与联系。',
        action: FilledButton.icon(
          onPressed: _newEntry,
          icon: const Icon(Icons.add_rounded, size: 18),
          label: const Text('新建知识点'),
        ),
      );
    }
    if (_loadingDetail) {
      return const Center(child: CircularProgressIndicator());
    }
    final entry = _detail;
    if (entry == null) {
      return const EmptyState(
        icon: Icons.article_outlined,
        title: '找不到这条知识点',
        message: '它可能已经被删除了。',
      );
    }
    return EntryDetailPanel(
      entry: entry,
      onEdit: _editSelected,
      onDelete: _deleteSelected,
      onChanged: () => _openEntry(entry.id),
      onOpenEntry: _openEntry,
    );
  }
}
