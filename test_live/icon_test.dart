import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Іконка застосунку: циферблат доби — жовті сегменти «світло є»,
/// темні — «немає», крапка — «зараз». Рендериться в PNG 1024×1024.
class _IconPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF1C1B18));
    final c = Offset(s / 2, s / 2);
    final r = s * 0.31;
    final stroke = s * 0.105;
    final rect = Rect.fromCircle(center: c, radius: r);
    const off = {10, 11, 12, 13, 14, 30, 31, 32, 33};
    final slot = 2 * math.pi / 48;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    for (var i = 0; i < 48; i++) {
      paint.color = off.contains(i) ? const Color(0xFF4A4740) : const Color(0xFFF2B705);
      canvas.drawArc(rect, -math.pi / 2 + i * slot + 0.02, slot - 0.04, false, paint);
    }
    // «Зараз» — крапка на кільці.
    final a = -math.pi / 2 + 21.5 * slot;
    final p = c + Offset(math.cos(a), math.sin(a)) * r;
    canvas.drawCircle(p, stroke * 0.72, Paint()..color = const Color(0xFF1C1B18));
    canvas.drawCircle(p, stroke * 0.5, Paint()..color = const Color(0xFFF3EFE6));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

void main() {
  testWidgets('icon', (t) async {
    t.view.physicalSize = const Size(1024, 1024);
    t.view.devicePixelRatio = 1;
    await t.pumpWidget(RepaintBoundary(
      child: CustomPaint(size: const Size(1024, 1024), painter: _IconPainter()),
    ));
    await expectLater(find.byType(RepaintBoundary).first, matchesGoldenFile('../assets/icon/icon.png'));
  });
}
