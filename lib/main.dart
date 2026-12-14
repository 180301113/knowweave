import 'package:material_ui/material_ui.dart';

import 'src/app_scope.dart';
import 'src/backup/backup_service.dart';
import 'src/data/database.dart';
import 'src/data/library_repository.dart';
import 'src/ui/home_shell.dart';
import 'src/ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final database = openAppDatabase();
  final repository = LibraryRepository(database);
  await repository.seedIfNeeded();
  final backup = BackupService(repository);
  final supportPath = (await repository.supportDirectory()).path;
  final themeMode = ValueNotifier<ThemeMode>(
    _parseThemeMode(await repository.getSetting('theme_mode')),
  );

  runApp(
    AppScope(
      repository: repository,
      backup: backup,
      supportPath: supportPath,
      themeMode: themeMode,
      child: const KnowHubApp(),
    ),
  );
}

ThemeMode _parseThemeMode(String? value) => switch (value) {
  'light' => ThemeMode.light,
  'dark' => ThemeMode.dark,
  _ => ThemeMode.system,
};

class KnowHubApp extends StatelessWidget {
  const KnowHubApp({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: scope.themeMode,
      builder: (context, mode, _) => MaterialApp(
        title: 'KnowHub',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: mode,
        locale: const Locale('zh', 'CN'),
        supportedLocales: const [Locale('zh', 'CN')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: const HomeShell(),
      ),
    );
  }
}
