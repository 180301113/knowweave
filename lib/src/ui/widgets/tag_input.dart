import 'package:material_ui/material_ui.dart';

import '../theme.dart';

class TagInput extends StatefulWidget {
  const TagInput({
    super.key,
    required this.initialTags,
    required this.onChanged,
    this.hint = '输入标签后按回车',
  });

  final List<String> initialTags;
  final ValueChanged<List<String>> onChanged;
  final String hint;

  @override
  State<TagInput> createState() => _TagInputState();
}

class _TagInputState extends State<TagInput> {
  late final List<String> _tags = [...widget.initialTags];
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _add() {
    final raw = _controller.text.trim().replaceAll(RegExp(r'[,，]$'), '');
    if (raw.isEmpty) return;
    if (!_tags.contains(raw)) {
      setState(() => _tags.add(raw));
      widget.onChanged(List.of(_tags));
    }
    _controller.clear();
  }

  void _remove(String tag) {
    setState(() => _tags.remove(tag));
    widget.onChanged(List.of(_tags));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_tags.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final tag in _tags)
                  Chip(
                    label: Text('#$tag'),
                    onDeleted: () => _remove(tag),
                    deleteIcon: const Icon(Icons.close_rounded, size: 14),
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ),
          ),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _controller,
                onSubmitted: (_) => _add(),
                onChanged: (value) {
                  if (value.endsWith(',') || value.endsWith('，')) {
                    _add();
                  }
                },
                style: theme.textTheme.bodyMedium,
                decoration: InputDecoration(
                  hintText: widget.hint,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 11,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filledTonal(
              onPressed: _add,
              icon: const Icon(Icons.add_rounded, size: 20),
              tooltip: '添加标签',
              style: IconButton.styleFrom(
                backgroundColor: AppTheme.softFill(context),
                foregroundColor: theme.colorScheme.onSurface,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
