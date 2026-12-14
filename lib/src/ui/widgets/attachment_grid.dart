import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../app_scope.dart';
import '../../data/models.dart';
import '../theme.dart';

class AttachmentGrid extends StatelessWidget {
  const AttachmentGrid({
    super.key,
    required this.attachments,
    this.onOpen,
    this.onRemove,
    this.thumbnailHeight = 96,
  });

  final List<AttachmentItem> attachments;
  final ValueChanged<AttachmentItem>? onOpen;
  final ValueChanged<AttachmentItem>? onRemove;
  final double thumbnailHeight;

  @override
  Widget build(BuildContext context) {
    if (attachments.isEmpty) return const SizedBox.shrink();
    final base = AppScope.of(context).supportPath;
    final theme = Theme.of(context);
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        for (final attachment in attachments)
          _Thumbnail(
            file: File(p.join(base, attachment.relativePath)),
            height: thumbnailHeight,
            onTap: () {
              if (onOpen != null) {
                onOpen!(attachment);
              } else {
                _showPreview(
                  context,
                  File(p.join(base, attachment.relativePath)),
                );
              }
            },
            onRemove: onRemove == null ? null : () => onRemove!(attachment),
            theme: theme,
          ),
      ],
    );
  }

  void _showPreview(BuildContext context, File file) {
    if (!file.existsSync()) return;
    showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.82),
      builder: (dialogContext) => GestureDetector(
        onTap: () => Navigator.of(dialogContext).pop(),
        child: InteractiveViewer(
          minScale: 0.5,
          maxScale: 5,
          child: Center(child: Image.file(file)),
        ),
      ),
    );
  }
}

class _Thumbnail extends StatelessWidget {
  const _Thumbnail({
    required this.file,
    required this.height,
    required this.onTap,
    required this.theme,
    this.onRemove,
  });

  final File file;
  final double height;
  final VoidCallback onTap;
  final VoidCallback? onRemove;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppTheme.softFill(context),
      borderRadius: BorderRadius.circular(10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Stack(
          children: [
            SizedBox(
              height: height,
              width: height * 1.3,
              child: file.existsSync()
                  ? Image.file(
                      file,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => _placeholder(context),
                    )
                  : _placeholder(context),
            ),
            if (onRemove != null)
              Positioned(
                right: 6,
                top: 6,
                child: Material(
                  color: Colors.black.withValues(alpha: 0.55),
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: onRemove,
                    child: const Padding(
                      padding: EdgeInsets.all(4),
                      child: Icon(
                        Icons.close_rounded,
                        size: 14,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _placeholder(BuildContext context) => Center(
    child: Icon(
      Icons.image_not_supported_outlined,
      size: 20,
      color: AppTheme.muted(context),
    ),
  );
}
