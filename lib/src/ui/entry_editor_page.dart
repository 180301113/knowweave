import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app_scope.dart';
import '../data/database.dart';
import '../data/models.dart';
import 'theme.dart';
import 'widgets/common.dart';
import 'widgets/entry_link_picker.dart';
import 'widgets/file_helpers.dart';
import 'widgets/markdown_view.dart';
import 'widgets/scroll_sync.dart';
import 'widgets/tag_input.dart';

class EntryEditorPage extends StatefulWidget {
  const EntryEditorPage({super.key, this.entryId, this.initialDomainId});

  final String? entryId;
  final String? initialDomainId;

  @override
  State<EntryEditorPage> createState() => _EntryEditorPageState();
}

class _EntryEditorPageState extends State<EntryEditorPage> {
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _notesController = TextEditingController();
  final ScrollController _editorScroll = ScrollController();
  final ScrollController _previewScroll = ScrollController();
  late final ScrollSync _scrollSync = ScrollSync(
    a: _editorScroll,
    b: _previewScroll,
  );
  final List<_LinkRow> _links = [];
  final List<String> _pendingImages = [];

  List<DomainRow> _domains = const [];
  List<TopicRow> _topics = const [];
  List<String> _tags = [];
  List<AttachmentItem> _attachments = [];

  String? _domainId;
  String? _topicId;
  bool _loading = true;
  bool _saving = false;
  bool _showPreview = false;
  bool _dirty = false;
  bool _initialized = false;

  bool get _editing => widget.entryId != null;

  @override
  void initState() {
    super.initState();
    _titleController.addListener(_markDirty);
    _notesController.addListener(_markDirty);
    _notesController.addListener(_refreshPreview);
    // Touch the lazy field so both controllers start in sync.
    _scrollSync;
  }

  void _refreshPreview() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      _load();
    }
  }

  Future<void> _load() async {
    final repository = AppScope.of(context).repository;
    final domains = await repository.liveDomains();
    EntryDetailData? detail;
    if (_editing) {
      detail = await repository.loadEntry(widget.entryId!);
    }

    var domainId =
        detail?.domainId ??
        widget.initialDomainId ??
        await repository.getSetting('last_domain');
    if (domains.every((domain) => domain.id != domainId)) {
      domainId = domains.isEmpty ? null : domains.first.id;
    }
    final topics = domainId == null
        ? <TopicRow>[]
        : await repository.topicsOf(domainId);

    if (!mounted) return;
    if (_editing && detail == null) {
      showToast(context, '这条知识点已不存在');
      Navigator.of(context).pop();
      return;
    }

    _titleController.text = detail?.title ?? '';
    _notesController.text = detail?.notes ?? '';
    _links
      ..clear()
      ..addAll(
        (detail?.sourceLinks ?? const []).map(
          (link) => _LinkRow(link.url, link.label, _markDirty),
        ),
      );
    _tags = detail?.tags.toList() ?? [];
    _attachments = detail?.attachments.toList() ?? [];

    var topicId = detail?.topicId;
    if (topicId != null && topics.every((topic) => topic.id != topicId)) {
      topicId = null;
    }

    setState(() {
      _domains = domains;
      _topics = topics;
      _domainId = domainId;
      _topicId = topicId;
      _loading = false;
      _dirty = false;
    });
  }

  void _markDirty() {
    if (!_dirty) _dirty = true;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _notesController.dispose();
    _scrollSync.dispose();
    _editorScroll.dispose();
    _previewScroll.dispose();
    for (final link in _links) {
      link.dispose();
    }
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Domain / topic changes
  // ---------------------------------------------------------------------------

  Future<void> _onDomainChanged(String? domainId) async {
    if (domainId == null || domainId == _domainId) return;
    final repository = AppScope.of(context).repository;
    final topics = await repository.topicsOf(domainId);
    if (!mounted) return;
    setState(() {
      _domainId = domainId;
      _topics = topics;
      _topicId = null;
      _dirty = true;
    });
  }

  Future<void> _createDomainInline() async {
    final name = await showNameDialog(
      context,
      title: '新建领域',
      hint: '例如：OpenUSD',
      confirmLabel: '创建',
    );
    if (name == null || !mounted) return;
    final repository = AppScope.of(context).repository;
    try {
      final domain = await repository.createDomain(name);
      final domains = await repository.liveDomains();
      if (!mounted) return;
      setState(() {
        _domains = domains;
        _domainId = domain.id;
        _topics = const [];
        _topicId = null;
        _dirty = true;
      });
    } catch (error) {
      if (mounted) showToast(context, error.toString());
    }
  }

  Future<void> _createTopicInline() async {
    if (_domainId == null) return;
    final name = await showNameDialog(
      context,
      title: '新建主题',
      hint: '例如：USD 基础',
      confirmLabel: '创建',
    );
    if (name == null || !mounted) return;
    final repository = AppScope.of(context).repository;
    try {
      final topic = await repository.createTopic(_domainId!, name);
      final topics = await repository.topicsOf(_domainId!);
      if (!mounted) return;
      setState(() {
        _topics = topics;
        _topicId = topic.id;
        _dirty = true;
      });
    } catch (error) {
      if (mounted) showToast(context, error.toString());
    }
  }

  // ---------------------------------------------------------------------------
  // Saving
  // ---------------------------------------------------------------------------

  Future<void> _save() async {
    if (_saving) return;
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      showToast(context, '标题不能为空');
      return;
    }
    if (_domainId == null) {
      showToast(context, '请先创建一个领域');
      return;
    }

    setState(() => _saving = true);
    final repository = AppScope.of(context).repository;
    final draft = EntryDraft(
      title: title,
      domainId: _domainId!,
      topicId: _topicId,
      notes: _notesController.text,
      sourceLinks: [
        for (final link in _links)
          if (link.url.text.trim().isNotEmpty)
            SourceLink(
              url: link.url.text.trim(),
              label: link.label.text.trim(),
            ),
      ],
      tags: List.of(_tags),
    );

    try {
      late String id;
      if (_editing) {
        id = widget.entryId!;
        await repository.updateEntry(id, draft);
      } else {
        id = await repository.createEntry(draft);
        for (final path in _pendingImages) {
          await repository.addAttachment(id, path);
        }
      }
      await repository.setSetting('last_domain', _domainId!);
      if (!mounted) return;
      _dirty = false;
      Navigator.of(context).pop(id);
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      showToast(context, '保存失败：$error');
    }
  }

  // ---------------------------------------------------------------------------
  // Images
  // ---------------------------------------------------------------------------

  Future<void> _addImage() async {
    final path = await pickImagePath();
    if (path == null || !mounted) return;
    if (!_editing) {
      setState(() => _pendingImages.add(path));
      _markDirty();
      return;
    }
    final repository = AppScope.of(context).repository;
    final row = await repository.addAttachment(widget.entryId!, path);
    if (!mounted) return;
    setState(() {
      _attachments.add(
        AttachmentItem(
          id: row.id,
          entryId: row.entryId,
          fileName: row.fileName,
          mimeType: row.mimeType,
          relativePath: row.relativePath,
          createdAt: DateTime.fromMillisecondsSinceEpoch(
            row.createdAt,
            isUtc: true,
          ),
        ),
      );
      _dirty = true;
    });
  }

  Future<void> _removeAttachment(AttachmentItem attachment) async {
    final repository = AppScope.of(context).repository;
    await repository.removeAttachment(attachment.id);
    if (!mounted) return;
    setState(() => _attachments.remove(attachment));
  }

  // ---------------------------------------------------------------------------
  // Markdown helpers
  // ---------------------------------------------------------------------------

  void _insertAroundSelection(String before, String after, String placeholder) {
    final value = _notesController.value;
    final text = value.text;
    final selection = value.selection;
    final start = selection.isValid ? selection.start : text.length;
    final end = selection.isValid ? selection.end : start;
    final selected = text.substring(start, end);
    final inner = selected.isEmpty ? placeholder : selected;
    final replacement = '$before$inner$after';
    final updated = text.replaceRange(start, end, replacement);
    _notesController.value = TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(
        offset: start + before.length + inner.length,
      ),
    );
    _markDirty();
  }

  void _insertLinePrefix(String prefix) {
    final value = _notesController.value;
    final text = value.text;
    final start = value.selection.isValid ? value.selection.start : text.length;
    final lineStart = text.lastIndexOf('\n', start == 0 ? 0 : start - 1) + 1;
    final updated = text.replaceRange(lineStart, lineStart, prefix);
    _notesController.value = TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(offset: start + prefix.length),
    );
    _markDirty();
  }

  Future<void> _insertReference() async {
    final repository = AppScope.of(context).repository;
    final entry = await showEntryLinkPicker(
      context,
      repository: repository,
      excludeId: widget.entryId,
    );
    if (entry == null) return;
    _insertAroundSelection('[[', ']]', entry.title);
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        final discard = await showConfirmDialog(
          context,
          title: '放弃编辑？',
          message: '还没有保存的内容会丢失。',
          confirmLabel: '放弃',
          destructive: true,
        );
        if (discard && context.mounted) {
          Navigator.of(context).pop();
        }
      },
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.keyS, control: true): _save,
        },
        child: Focus(
          autofocus: false,
          child: Scaffold(
            appBar: AppBar(
              leading: IconButton(
                tooltip: '关闭',
                onPressed: () => Navigator.maybePop(context),
                icon: const Icon(Icons.close_rounded),
              ),
              title: Text(_editing ? '编辑知识点' : '新建知识点'),
              actions: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  child: FilledButton.icon(
                    onPressed: _saving ? null : _save,
                    icon: _saving
                        ? const SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.check_rounded, size: 18),
                    label: const Text('保存'),
                  ),
                ),
              ],
            ),
            body: _loading
                ? const Center(child: CircularProgressIndicator())
                : _domains.isEmpty
                ? EmptyState(
                    icon: Icons.folder_open_rounded,
                    title: '还没有领域',
                    message: '先创建一个领域，再开始记录知识点。',
                    action: FilledButton.icon(
                      onPressed: _createDomainInline,
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('新建领域'),
                    ),
                  )
                : LayoutBuilder(
                    builder: (context, constraints) {
                      final wide = constraints.maxWidth >= 980;
                      return SingleChildScrollView(
                        padding: EdgeInsets.symmetric(
                          horizontal: constraints.maxWidth >= 700 ? 32 : 16,
                          vertical: 22,
                        ),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 1160),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _buildBasics(theme),
                                const SizedBox(height: 26),
                                _buildSources(theme),
                                const SizedBox(height: 26),
                                if (wide)
                                  SizedBox(
                                    height: _notesPaneHeight(context),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Expanded(
                                          flex: 6,
                                          child: _buildNotes(theme),
                                        ),
                                        const SizedBox(width: 18),
                                        Expanded(
                                          flex: 5,
                                          child: _buildPreview(
                                            theme,
                                            scrollable: true,
                                          ),
                                        ),
                                      ],
                                    ),
                                  )
                                else ...[
                                  _buildNotesToolbar(theme, compact: true),
                                  const SizedBox(height: 8),
                                  if (_showPreview)
                                    _buildPreview(theme)
                                  else
                                    _buildNotesField(),
                                ],
                                const SizedBox(height: 26),
                                _buildImages(theme),
                                const SizedBox(height: 40),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildBasics(ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _titleController,
          autofocus: !_editing,
          style: theme.textTheme.headlineSmall?.copyWith(fontSize: 24),
          decoration: const InputDecoration(
            hintText: '标题，例如：合成层与引用的区别',
            filled: false,
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            contentPadding: EdgeInsets.zero,
            isDense: true,
          ),
        ),
        const SizedBox(height: 18),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: _domainId,
                decoration: const InputDecoration(labelText: '领域'),
                items: [
                  for (final domain in _domains)
                    DropdownMenuItem(
                      value: domain.id,
                      child: Text(
                        domain.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: _onDomainChanged,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: _topicId ?? '',
                decoration: const InputDecoration(labelText: '主题'),
                items: [
                  const DropdownMenuItem(value: '', child: Text('不分组')),
                  for (final topic in _topics)
                    DropdownMenuItem(
                      value: topic.id,
                      child: Text(
                        topic.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (value) {
                  setState(() {
                    _topicId = (value == null || value.isEmpty) ? null : value;
                    _dirty = true;
                  });
                },
              ),
            ),
            const SizedBox(width: 4),
            IconButton(
              tooltip: '新建主题',
              onPressed: _createTopicInline,
              icon: const Icon(Icons.create_new_folder_outlined, size: 20),
            ),
          ],
        ),
        const SizedBox(height: 16),
        SectionLabel('标签'),
        const SizedBox(height: 8),
        TagInput(
          initialTags: _tags,
          onChanged: (tags) {
            _tags = tags;
            _markDirty();
          },
        ),
      ],
    );
  }

  Widget _buildSources(ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionLabel(
          '官方资料',
          trailing: TextButton.icon(
            onPressed: () {
              setState(() => _links.add(_LinkRow('', '', _markDirty)));
            },
            icon: const Icon(Icons.add_rounded, size: 16),
            label: const Text('添加链接'),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          '粘贴官方文档或课程的地址；备注可选。',
          style: theme.textTheme.bodySmall?.copyWith(
            color: AppTheme.muted(context),
          ),
        ),
        const SizedBox(height: 10),
        if (_links.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppTheme.softFill(context),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              '还没有官方资料链接',
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppTheme.muted(context),
              ),
            ),
          )
        else
          for (var index = 0; index < _links.length; index++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 5,
                    child: TextField(
                      controller: _links[index].url,
                      keyboardType: TextInputType.url,
                      decoration: const InputDecoration(
                        hintText: 'https://…',
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 3,
                    child: TextField(
                      controller: _links[index].label,
                      decoration: const InputDecoration(
                        hintText: '备注（可选）',
                        isDense: true,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: '删除链接',
                    onPressed: () {
                      setState(() {
                        _links.removeAt(index).dispose();
                        _dirty = true;
                      });
                    },
                    icon: const Icon(Icons.remove_circle_outline, size: 19),
                  ),
                ],
              ),
            ),
      ],
    );
  }

  /// Height of the side-by-side editor/preview area on wide screens.
  double _notesPaneHeight(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height * 0.62;
    return height.clamp(420.0, 760.0);
  }

  Widget _buildNotes(ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionLabel('心得/知识库'),
        const SizedBox(height: 8),
        _buildNotesToolbar(theme),
        const SizedBox(height: 8),
        Expanded(child: _buildNotesField(expanded: true)),
      ],
    );
  }

  Widget _buildNotesToolbar(ThemeData theme, {bool compact = false}) {
    final iconColor = AppTheme.muted(context);
    Widget button(IconData icon, String tooltip, VoidCallback onPressed) =>
        IconButton(
          tooltip: tooltip,
          onPressed: onPressed,
          visualDensity: VisualDensity.compact,
          iconSize: 18,
          color: iconColor,
          icon: Icon(icon),
        );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      decoration: BoxDecoration(
        color: AppTheme.softFill(context),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  button(Icons.format_bold_rounded, '加粗', () {
                    _insertAroundSelection('**', '**', '加粗文字');
                  }),
                  button(
                    Icons.title_rounded,
                    '标题',
                    () => _insertLinePrefix('## '),
                  ),
                  button(
                    Icons.format_list_bulleted_rounded,
                    '列表',
                    () => _insertLinePrefix('- '),
                  ),
                  button(Icons.code_rounded, '行内代码', () {
                    _insertAroundSelection('`', '`', '代码');
                  }),
                  button(Icons.data_object_rounded, '代码块', () {
                    _insertAroundSelection('\n```\n', '\n```\n', '代码');
                  }),
                  button(Icons.link_rounded, '插入引用', _insertReference),
                  button(Icons.image_outlined, '添加图片', _addImage),
                ],
              ),
            ),
          ),
          if (compact)
            TextButton.icon(
              onPressed: () => setState(() => _showPreview = !_showPreview),
              icon: Icon(
                _showPreview
                    ? Icons.edit_note_rounded
                    : Icons.visibility_outlined,
                size: 17,
              ),
              label: Text(_showPreview ? '编辑' : '预览'),
            ),
        ],
      ),
    );
  }

  Widget _buildNotesField({bool expanded = false}) {
    return TextField(
      controller: _notesController,
      scrollController: expanded ? _editorScroll : null,
      expands: expanded,
      minLines: expanded ? null : 16,
      maxLines: expanded ? null : 40,
      textAlignVertical: expanded ? TextAlignVertical.top : null,
      keyboardType: TextInputType.multiline,
      textInputAction: TextInputAction.newline,
      style: Theme.of(context).textTheme.bodyLarge?.copyWith(height: 1.75),
      decoration: const InputDecoration(
        hintText: '记录你的理解、心得，以及它和已有知识的联系…\n支持 Markdown；用「插入引用」关联其他知识点。',
        alignLabelWithHint: true,
      ),
    );
  }

  Widget _buildPreview(ThemeData theme, {bool scrollable = false}) {
    final content = _notesController.text.trim().isEmpty
        ? Text(
            '心得/知识库预览会显示在这里。',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: AppTheme.muted(context),
            ),
          )
        : MarkdownView(data: _notesController.text);

    final header = Row(
      children: [
        Icon(
          Icons.visibility_outlined,
          size: 15,
          color: AppTheme.muted(context),
        ),
        const SizedBox(width: 6),
        Text(
          '预览',
          style: theme.textTheme.labelSmall?.copyWith(
            color: AppTheme.muted(context),
            letterSpacing: 0.8,
          ),
        ),
      ],
    );

    final decoration = BoxDecoration(
      color: theme.colorScheme.surface,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: theme.colorScheme.outlineVariant),
    );

    if (scrollable) {
      return Container(
        decoration: decoration,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 0),
              child: header,
            ),
            const SizedBox(height: 12),
            Expanded(
              child: Scrollbar(
                controller: _previewScroll,
                child: SingleChildScrollView(
                  controller: _previewScroll,
                  padding: const EdgeInsets.fromLTRB(18, 0, 18, 20),
                  child: content,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      constraints: const BoxConstraints(minHeight: 300),
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 20),
      decoration: decoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [header, const SizedBox(height: 12), content],
      ),
    );
  }

  Widget _buildImages(ThemeData theme) {
    final base = AppScope.of(context).supportPath;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionLabel(
          '图片',
          trailing: TextButton.icon(
            onPressed: _addImage,
            icon: const Icon(Icons.add_photo_alternate_outlined, size: 17),
            label: const Text('添加图片'),
          ),
        ),
        const SizedBox(height: 8),
        if (_attachments.isEmpty && _pendingImages.isEmpty)
          Text(
            '截图或示意图可以放在这里，导出知识库时会一并打包。',
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppTheme.muted(context),
            ),
          )
        else
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final attachment in _attachments)
                _EditorImage(
                  image: FileImage(File('$base/${attachment.relativePath}')),
                  onRemove: () => _removeAttachment(attachment),
                ),
              for (var index = 0; index < _pendingImages.length; index++)
                _EditorImage(
                  filePath: _pendingImages[index],
                  onRemove: () {
                    setState(() => _pendingImages.removeAt(index));
                  },
                ),
            ],
          ),
      ],
    );
  }
}

class _EditorImage extends StatelessWidget {
  const _EditorImage({this.image, this.filePath, required this.onRemove});

  final ImageProvider? image;
  final String? filePath;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: SizedBox(
            width: 124,
            height: 92,
            child: filePath != null
                ? Image.file(
                    File(filePath!),
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => _missing(context),
                  )
                : Image(
                    image: image!,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => _missing(context),
                  ),
          ),
        ),
        Positioned(
          right: 5,
          top: 5,
          child: Material(
            color: Colors.black.withValues(alpha: 0.55),
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onRemove,
              child: const Padding(
                padding: EdgeInsets.all(4),
                child: Icon(Icons.close_rounded, size: 13, color: Colors.white),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _missing(BuildContext context) => Container(
    color: AppTheme.softFill(context),
    alignment: Alignment.center,
    child: Icon(
      Icons.image_not_supported_outlined,
      size: 18,
      color: AppTheme.muted(context),
    ),
  );
}

class _LinkRow {
  _LinkRow(String url, String label, VoidCallback onChanged)
    : url = TextEditingController(text: url),
      label = TextEditingController(text: label) {
    this.url.addListener(onChanged);
    this.label.addListener(onChanged);
  }

  final TextEditingController url;
  final TextEditingController label;

  void dispose() {
    url.dispose();
    label.dispose();
  }
}
