import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const ink = Color(0xFF1C1B18), yellow = Color(0xFFF2B705), paper = Color(0xFFF3EFE6), grey = Color(0xFF4A4740);

void ring(Canvas canvas, double s, Color on, Color off, Color dot, Color dotEdge) {
  final c = Offset(s / 2, s / 2);
  final r = s * 0.31, stroke = s * 0.105;
  const offSlots = {10, 11, 12, 13, 14, 30, 31, 32, 33};
  final slot = 2 * math.pi / 48;
  final paint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = stroke;
  for (var i = 0; i < 48; i++) {
    paint.color = offSlots.contains(i) ? off : on;
    canvas.drawArc(Rect.fromCircle(center: c, radius: r), -math.pi / 2 + i * slot + 0.02, slot - 0.04, false, paint);
  }
  final a = -math.pi / 2 + 21.5 * slot;
  final p = c + Offset(math.cos(a), math.sin(a)) * r;
  canvas.drawCircle(p, stroke * 0.72, Paint()..color = dotEdge);
  canvas.drawCircle(p, stroke * 0.5, Paint()..color = dot);
}

void bolt(Canvas canvas, double s, Color color) {
  final path = Path()
    ..moveTo(s * 0.56, s * 0.18)
    ..lineTo(s * 0.30, s * 0.56)
    ..lineTo(s * 0.48, s * 0.56)
    ..lineTo(s * 0.42, s * 0.84)
    ..lineTo(s * 0.71, s * 0.42)
    ..lineTo(s * 0.53, s * 0.42)
    ..close();
  canvas.drawPath(path, Paint()..color = color);
}

class P extends CustomPainter {
  P(this.v);
  final int v;
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    switch (v) {
      case 1: // жовтий фон, темне кільце
        canvas.drawRect(Offset.zero & size, Paint()..color = yellow);
        ring(canvas, s, ink, const Color(0xFFC99A04), paper, yellow);
      case 2: // темний фон, жовта блискавка в кільці
        canvas.drawRect(Offset.zero & size, Paint()..color = ink);
        canvas.drawCircle(Offset(s / 2, s / 2), s * 0.36, Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = s * 0.05
          ..color = grey);
        canvas.drawArc(Rect.fromCircle(center: Offset(s / 2, s / 2), radius: s * 0.36), -math.pi / 2, math.pi * 1.45, false, Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = s * 0.05
          ..strokeCap = StrokeCap.round
          ..color = yellow);
        bolt(canvas, s, yellow);
      default: // світлий фон, темна блискавка
        canvas.drawRect(Offset.zero & size, Paint()..color = paper);
        canvas.drawCircle(Offset(s / 2, s / 2), s * 0.34, Paint()..color = yellow);
        bolt(canvas, s, ink);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter o) => false;
}

void main() {
  for (final v in [1, 2, 3]) {
    testWidgets('variant $v', (t) async {
      t.view.physicalSize = const Size(512, 512);
      t.view.devicePixelRatio = 1;
      await t.pumpWidget(RepaintBoundary(child: CustomPaint(size: const Size(512, 512), painter: P(v))));
      await expectLater(find.byType(RepaintBoundary).first, matchesGoldenFile('shots/icon_$v.png'));
    });
  }
}
