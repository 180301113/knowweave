import 'package:material_ui/material_ui.dart';

import '../../data/models.dart';
import '../theme.dart';
import 'relative_time.dart';

class EntryListTile extends StatelessWidget {
  const EntryListTile({
    super.key,
    required this.item,
    required this.selected,
    required this.onTap,
    this.showDomain = true,
  });

  final EntryListItem item;
  final bool selected;
  final VoidCallback onTap;
  final bool showDomain;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final meta = [
      if (showDomain) item.domainName,
      if (item.topicName != null) item.topicName!,
    ].join(' · ');

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          hoverColor: AppTheme.softFill(context),
          splashColor: theme.colorScheme.primary.withValues(alpha: 0.06),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            curve: Curves.easeOut,
            padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
            decoration: BoxDecoration(
              color: selected
                  ? theme.colorScheme.primary.withValues(alpha: 0.075)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
              border: Border(
                left: BorderSide(
                  width: 3,
                  color: selected
                      ? theme.colorScheme.primary
                      : Colors.transparent,
                ),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontSize: 14.5,
                          color: selected
                              ? theme.colorScheme.primary
                              : theme.colorScheme.onSurface,
                        ),
                      ),
                    ),
                    if (item.attachmentCount > 0) ...[
                      const SizedBox(width: 6),
                      Icon(
                        Icons.attach_file_rounded,
                        size: 13,
                        color: AppTheme.muted(context),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  item.snippet.isEmpty ? '（还没有写下心得）' : item.snippet,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: AppTheme.muted(context),
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        meta,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: AppTheme.muted(context),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      formatRelativeTime(item.updatedAt),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: AppTheme.muted(context).withValues(alpha: 0.8),
                      ),
                    ),
                  ],
                ),
                if (item.tags.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    item.tags.take(4).map((tag) => '#$tag').join('   '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.primary.withValues(alpha: 0.65),
                      letterSpacing: 0,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
