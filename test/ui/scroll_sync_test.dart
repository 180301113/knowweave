import 'package:flutter_test/flutter_test.dart';
import 'package:knowhub/src/ui/widgets/scroll_sync.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('scrolling one pane scrolls the other proportionally', (
    tester,
  ) async {
    final a = ScrollController();
    final b = ScrollController();
    final sync = ScrollSync(a: a, b: b);
    addTearDown(() {
      sync.dispose();
      a.dispose();
      b.dispose();
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  controller: a,
                  child: const SizedBox(height: 2400, width: 100),
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  controller: b,
                  child: const SizedBox(height: 1200, width: 100),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    expect(a.position.maxScrollExtent, greaterThan(0));
    expect(b.position.maxScrollExtent, greaterThan(0));

    // Editor drives the preview.
    a.jumpTo(a.position.maxScrollExtent / 2);
    await tester.pump();
    expect(b.offset, closeTo(b.position.maxScrollExtent * 0.5, 1.0));

    // Preview drives the editor back.
    b.jumpTo(b.position.maxScrollExtent);
    await tester.pump();
    expect(a.offset, closeTo(a.position.maxScrollExtent, 1.0));

    // And back to the top from the editor side.
    a.jumpTo(0);
    await tester.pump();
    expect(b.offset, closeTo(0, 1.0));
  });

  testWidgets('a pane without scrollable content does not move', (
    tester,
  ) async {
    final a = ScrollController();
    final b = ScrollController();
    final sync = ScrollSync(a: a, b: b);
    addTearDown(() {
      sync.dispose();
      a.dispose();
      b.dispose();
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  controller: a,
                  child: const SizedBox(height: 2400, width: 100),
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  controller: b,
                  child: const SizedBox(height: 50, width: 100),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    expect(b.position.maxScrollExtent, 0);
    a.jumpTo(a.position.maxScrollExtent / 2);
    await tester.pump();
    expect(b.offset, 0);
    expect(tester.takeException(), isNull);
  });
}
