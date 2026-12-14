import 'dart:io';

import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:url_launcher/url_launcher.dart';

import '../../app_scope.dart';
import '../theme.dart';

final RegExp _referencePattern = RegExp(r'\[\[([^\[\]\n]+?)\]\]');

/// Renders notes as GitHub-flavoured Markdown, turning `[[title]]` tokens
/// into tappable references.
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
