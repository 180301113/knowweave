import 'package:material_ui/material_ui.dart';

/// Keeps two scroll controllers on roughly the same part of their content by
/// mapping offsets proportionally. Either controller can drive the other.
class ScrollSync {
  ScrollSync({required this.a, required this.b}) {
    a.addListener(_onA);
    b.addListener(_onB);
  }

  final ScrollController a;
  final ScrollController b;
  bool _syncing = false;

  void _onA() => _sync(a, b);
  void _onB() => _sync(b, a);

  void _sync(ScrollController source, ScrollController target) {
    if (_syncing) return;
    if (!source.hasClients || !target.hasClients) return;
    final sourceMax = source.position.maxScrollExtent;
    final targetMax = target.position.maxScrollExtent;
    if (sourceMax <= 0 || targetMax <= 0) return;
    final ratio = (source.offset / sourceMax).clamp(0.0, 1.0);
    final targetOffset = ratio * targetMax;
    if ((target.offset - targetOffset).abs() < 0.5) return;
    _syncing = true;
    try {
      target.jumpTo(targetOffset);
    } finally {
      _syncing = false;
    }
  }

  void dispose() {
    a.removeListener(_onA);
    b.removeListener(_onB);
  }
}
