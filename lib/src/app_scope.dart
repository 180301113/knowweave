import 'package:material_ui/material_ui.dart';

import 'backup/backup_service.dart';
import 'data/library_repository.dart';

/// App-wide services, accessible from any widget.
class AppScope extends InheritedWidget {
  const AppScope({
    super.key,
    required this.repository,
    required this.backup,
    required this.supportPath,
    required this.themeMode,
    required super.child,
  });

  final LibraryRepository repository;
  final BackupService backup;

  /// Absolute path of the app support directory (contains `attachments/`).
  final String supportPath;

  final ValueNotifier<ThemeMode> themeMode;

  static AppScope of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope is missing above this widget');
    return scope!;
  }

  @override
  bool updateShouldNotify(AppScope oldWidget) =>
      repository != oldWidget.repository ||
      backup != oldWidget.backup ||
      supportPath != oldWidget.supportPath ||
      themeMode != oldWidget.themeMode;
}
