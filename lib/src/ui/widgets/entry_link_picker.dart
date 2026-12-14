import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../data/library_repository.dart';
import '../../data/models.dart';
import '../theme.dart';

/// Search dialog used by the editor to insert a `[[reference]]`.
Future<RelatedEntry?> showEntryLinkPicker(
  BuildContext context, {
  required LibraryRepository repository,
  String? excludeId,
}) {
  return showDialog<RelatedEntry>(
    context: context,
    builder: (_) =>
        _EntryLinkPickerDialog(repository: repository, excludeId: excludeId),
  );
}

class _EntryLinkPickerDialog extends StatefulWidget {
  const _EntryLinkPickerDialog({required this.repository, this.excludeId});

  final LibraryRepository repository;
  final String? excludeId;

  @override
  State<_EntryLinkPickerDialog> createState() => _EntryLinkPickerDialogState();
}

class _EntryLinkPickerDialogState extends State<_EntryLinkPickerDialog> {
  final TextEditingController _controller = TextEditingController();
  Timer? _debounce;
  List<RelatedEntry> _results = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _search('');
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _search(String query) async {
    final results = await widget.repository.searchEntryTitles(
      query,
      excludeId: widget.excludeId,
      limit: 100,
    );
    if (!mounted) return;
    setState(() {
      _results = results;
      _loading = false;
    });
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 180), () => _search(value));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Dialog(
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480, maxHeight: 560),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
              child: Row(
                children: [
                  Text('插入引用', style: theme.textTheme.titleMedium),
                  const Spacer(),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, size: 20),
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: TextField(
                controller: _controller,
                autofocus: true,
                onChanged: _onChanged,
                decoration: const InputDecoration(
                  hintText: '搜索条目标题',
                  prefixIcon: Icon(Icons.search_rounded, size: 20),
                  isDense: true,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Flexible(
              child: _loading
                  ? const Padding(
                      padding: EdgeInsets.all(32),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  : _results.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(32),
                      child: Text(
                        '没有找到条目',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: AppTheme.muted(context),
                        ),
                      ),
                    )
                  : ListView.builder(
                      shrinkWrap: true,
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      itemCount: _results.length,
                      itemBuilder: (context, index) {
                        final entry = _results[index];
                        return ListTile(
                          dense: true,
                          leading: Icon(
                            Icons.article_outlined,
                            size: 18,
                            color: AppTheme.muted(context),
                          ),
                          title: Text(
                            entry.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          onTap: () => Navigator.of(context).pop(entry),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
