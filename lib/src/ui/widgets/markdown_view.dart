import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:url_launcher/url_launcher.dart';

import '../../app_scope.dart';
import '../theme.dart';

final RegExp _referencePattern = RegExp(r'\[\[([^\[\]\n]+?)\]\]');

/// Renders notes as GitHub-flavoured Markdown, turning `[[title]]` tokens
/// into tappable references and giving fenced code blocks a copy button.
class MarkdownView extends StatelessWidget {
  const MarkdownView({
    super.key,
    required this.data,
    this.onOpenReference,
    this.padding = EdgeInsets.zero,
  });

  final String data;
  final ValueChanged<String>? onOpenReference;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final soft = AppTheme.softFill(context);
    final body = theme.textTheme.bodyLarge?.copyWith(
      fontSize: 15,
      height: 1.82,
    );
    final sheet = MarkdownStyleSheet(
      p: body,
      a: TextStyle(
        color: theme.colorScheme.primary,
        decoration: TextDecoration.underline,
        decorationColor: theme.colorScheme.primary.withValues(alpha: 0.3),
      ),
      em: const TextStyle(fontStyle: FontStyle.italic),
      strong: const TextStyle(fontWeight: FontWeight.w600),
      del: const TextStyle(decoration: TextDecoration.lineThrough),
      h1: theme.textTheme.headlineSmall?.copyWith(fontSize: 20),
      h2: theme.textTheme.titleLarge?.copyWith(fontSize: 17),
      h3: theme.textTheme.titleMedium?.copyWith(fontSize: 15.5),
      h4: body?.copyWith(fontWeight: FontWeight.w600),
      h5: body?.copyWith(fontWeight: FontWeight.w600),
      h6: body?.copyWith(
        fontWeight: FontWeight.w600,
        color: AppTheme.muted(context),
      ),
      blockSpacing: 14,
      listIndent: 20,
      listBullet: body,
      code: TextStyle(
        fontFamily: 'Consolas',
        fontSize: 13,
        backgroundColor: soft,
        color: theme.colorScheme.onSurface,
      ),
      codeblockDecoration: BoxDecoration(
        color: soft,
        borderRadius: BorderRadius.circular(10),
      ),
      codeblockPadding: const EdgeInsets.all(14),
      blockquote: theme.textTheme.bodyMedium?.copyWith(
        color: AppTheme.muted(context),
        fontStyle: FontStyle.normal,
      ),
      blockquoteDecoration: BoxDecoration(
        color: soft,
        borderRadius: BorderRadius.circular(8),
      ),
      blockquotePadding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
      tableHead: const TextStyle(fontWeight: FontWeight.w600),
      tableBody: body,
      tableBorder: TableBorder.all(
        color: theme.colorScheme.outlineVariant,
        width: 1,
      ),
      tableCellsPadding: const EdgeInsets.symmetric(
        horizontal: 10,
        vertical: 6,
      ),
      horizontalRuleDecoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: theme.colorScheme.outlineVariant),
        ),
      ),
      checkbox: body,
      img: body,
    );

    final rendered = data.replaceAllMapped(_referencePattern, (match) {
      final title = match.group(1)!.trim();
      if (title.isEmpty) return match.group(0)!;
      return '[$title](khref:${Uri.encodeComponent(title)})';
    });

    return Padding(
      padding: padding,
      child: MarkdownBody(
        data: rendered,
        selectable: true,
        styleSheet: sheet,
        builders: {'pre': _CodeBlockBuilder()},
        onTapLink: (text, href, title) {
          if (href == null) return;
          if (href.startsWith('khref:')) {
            onOpenReference?.call(Uri.decodeComponent(href.substring(6)));
            return;
          }
          final uri = Uri.tryParse(href);
          if (uri == null) return;
          if (uri.scheme == 'http' || uri.scheme == 'https') {
            launchUrl(uri, mode: LaunchMode.externalApplication);
          }
        },
        imageBuilder: (uri, title, alt) {
          if (uri.scheme == 'http' || uri.scheme == 'https') {
            return const SizedBox.shrink();
          }
          final relative = uri.path.isEmpty ? uri.toString() : uri.path;
          if (relative.startsWith('assets/')) {
            return ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: Image.asset(
                  relative,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => const _MissingImage(),
                ),
              ),
            );
          }
          final file = File(p.join(AppScope.of(context).supportPath, relative));
          if (!file.existsSync()) {
            return const _MissingImage();
          }
          return ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Image.file(
                file,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => const _MissingImage(),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Replaces the default `pre` rendering with a code card that has a copy
/// button, so code can be taken out without entering edit mode.
class _CodeBlockBuilder extends MarkdownElementBuilder {
  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    var code = element.textContent;
    if (code.endsWith('\n')) {
      code = code.substring(0, code.length - 1);
    }
    return _CodeBlock(code: code, language: _languageOf(element));
  }

  String? _languageOf(md.Element element) {
    final children = element.children;
    if (children == null || children.isEmpty) return null;
    final first = children.first;
    if (first is! md.Element) return null;
    final cls = first.attributes['class'];
    if (cls != null && cls.startsWith('language-')) {
      final language = cls.substring('language-'.length).trim();
      return language.isEmpty ? null : language;
    }
    return null;
  }
}

class _CodeBlock extends StatefulWidget {
  const _CodeBlock({required this.code, this.language});

  final String code;
  final String? language;

  @override
  State<_CodeBlock> createState() => _CodeBlockState();
}

class _CodeBlockState extends State<_CodeBlock> {
  bool _copied = false;
  Timer? _resetTimer;

  @override
  void dispose() {
    _resetTimer?.cancel();
    super.dispose();
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.code));
    if (!mounted) return;
    setState(() => _copied = true);
    _resetTimer?.cancel();
    _resetTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = AppTheme.muted(context);
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.softFill(context),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.55),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 6, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    widget.language ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: muted,
                      letterSpacing: 0.6,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: _copy,
                  icon: Icon(
                    _copied ? Icons.check_rounded : Icons.copy_rounded,
                    size: 14,
                  ),
                  label: Text(_copied ? '已复制' : '复制'),
                  style: TextButton.styleFrom(
                    foregroundColor: _copied
                        ? theme.colorScheme.primary
                        : muted,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    textStyle: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
            child: SelectableText(
              widget.code,
              style: TextStyle(
                fontFamily: 'Consolas',
                fontSize: 13,
                height: 1.6,
                color: theme.colorScheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MissingImage extends StatelessWidget {
  const _MissingImage();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 200,
      height: 80,
      decoration: BoxDecoration(
        color: AppTheme.softFill(context),
        borderRadius: BorderRadius.circular(8),
      ),
      alignment: Alignment.center,
      child: Text(
        '图片不可用',
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: AppTheme.muted(context)),
      ),
    );
  }
}
