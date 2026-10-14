import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models.dart';
import '../sources/common.dart';
import '../i18n.dart';
import '../theme.dart';

/// Циферблат на 24 години: 48 сегментів по 30 хв, північ угорі.
/// Кільце показує наступні 24 години від «зараз»: після крапки — сьогодні,
/// до неї — уже завтра. Тож воно завжди збігається з написом у центрі.
class DayDial extends StatelessWidget {
  const DayDial({
    super.key,
    required this.intervals,
    required this.now,
    required this.child,
    this.size = 280,
  });

  final List<PowerInterval> intervals;
  final int now;
  final Widget child;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _DialPainter(intervals: intervals, now: now, palette: context.palette),
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(size * 0.2),
            child: child,
          ),
        ),
      ),
    );
  }
}

class _DialPainter extends CustomPainter {
  _DialPainter({required this.intervals, required this.now, required this.palette});

  final List<PowerInterval> intervals;
  final int now;
  final Palette palette;

  static const _stroke = 20.0;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.width / 2 - 26;
    final rect = Rect.fromCircle(center: center, radius: radius);
    final slot = 2 * math.pi / 48;
    const gap = 0.012;
    final dayStart = kyivToday(now);
    final nowSlot = (now - dayStart) / 1800;

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _stroke
      ..strokeCap = StrokeCap.butt;

    for (var i = 0; i < 48; i++) {
      // Найближчий у майбутньому момент цієї позиції на циферблаті.
      var t = dayStart + i * 1800;
      if (i + 1 <= nowSlot) t += 86400;
      final mid = t + 900;
      final iv = intervals.where((x) => x.start <= mid && mid < x.end).firstOrNull;
      paint.color = iv == null ? palette.line : palette.of(iv.power);
      canvas.drawArc(
        rect,
        -math.pi / 2 + i * slot + gap / 2,
        slot - gap,
        false,
        paint,
      );
    }

    // Мітки годин зовні кільця.
    final tick = Paint()
      ..color = palette.muted
      ..strokeWidth = 1;
    for (var h = 0; h < 24; h++) {
      final a = -math.pi / 2 + h * 2 * math.pi / 24;
      final major = h % 6 == 0;
      final r1 = radius + _stroke / 2 + 3;
      final r2 = r1 + (major ? 6 : 3);
      canvas.drawLine(
        center + Offset(math.cos(a), math.sin(a)) * r1,
        center + Offset(math.cos(a), math.sin(a)) * r2,
        tick,
      );
      if (major) {
        final tp = TextPainter(
          text: TextSpan(
            text: h.toString().padLeft(2, '0'),
            style: numbers(10.5, color: palette.muted),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        final pos = center + Offset(math.cos(a), math.sin(a)) * (r2 + 9);
        tp.paint(canvas, pos - Offset(tp.width / 2, tp.height / 2));
      }
    }

    // Поточний момент.
    if (nowSlot >= 0 && nowSlot < 48) {
      final a = -math.pi / 2 + nowSlot * slot;
      final p = center + Offset(math.cos(a), math.sin(a)) * radius;
      canvas.drawCircle(p, _stroke / 2 + 3, Paint()..color = palette.paper);
      canvas.drawCircle(p, _stroke / 2 - 2, Paint()..color = palette.ink);
    }
  }

  @override
  bool shouldRepaint(_DialPainter old) =>
      old.now != now || old.intervals != intervals || old.palette != palette;
}

/// Підпис під циферблатом: що означають кольори.
class DialLegend extends StatelessWidget {
  const DialLegend({super.key, this.maybe = false});
  final bool maybe;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget item(Color c, String t) => Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 10, height: 10, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3))),
          const SizedBox(width: 6),
          Text(t, style: body(13, color: p.muted)),
        ]);
    return Column(children: [
      Wrap(alignment: WrapAlignment.center, spacing: 16, runSpacing: 6, children: [
        item(p.light, tr('світло є')),
        item(p.dark, tr('світла немає')),
        if (maybe) item(p.maybe, tr('можливо')),
      ]),
      const SizedBox(height: 6),
      Text(tr('Коло — найближчі 24 години, крапка — зараз'),
          textAlign: TextAlign.center, style: body(12.5, color: p.muted)),
    ]);
  }
}
