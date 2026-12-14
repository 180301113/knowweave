import 'package:material_ui/material_ui.dart';

import 'desktop_home.dart';
import 'mobile_home.dart';

/// Chooses the three-pane desktop layout or the mobile tab layout.
class HomeShell extends StatelessWidget {
  const HomeShell({super.key});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 1024) {
          return const DesktopHome();
        }
        return const MobileHome();
      },
    );
  }
}
