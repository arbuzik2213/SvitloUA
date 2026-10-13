import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../i18n.dart';
import '../models.dart';
import '../places.dart';
import '../sources/common.dart';
import '../stats.dart';
import '../theme.dart';
import '../widgets/pressable.dart';

/// Скільки годин без світла було за графіком: тиждень, місяць, по днях.
class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key, required this.place});
  final Place place;

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  Map<int, int>? _history;

  @override
  void initState() {
    super.initState();
    StatsStore.instance.daysFor(widget.place.id).then((h) {
      if (mounted) setState(() => _history = h);
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final h = _history;
    final today = kyivToday();

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 48),
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Pressable(
                onTap: () => Navigator.pop(context),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(0, 8, 16, 8),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(CupertinoIcons.back, color: p.ink, size: 22),
                    const SizedBox(width: 2),
                    Text(tr('Назад'), style: body(16, color: p.ink)),
                  ]),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(widget.place.name.toUpperCase(), style: label(p.muted)),
            const SizedBox(height: 6),
            Text(tr('Статистика'), style: display(30, color: p.ink)),
            const SizedBox(height: 24),
            if (h == null)
              const Padding(
                padding: EdgeInsets.only(top: 60),
                child: Center(child: CupertinoActivityIndicator()),
              )
            else if (h.isEmpty)
              Text(
                tr('Поки немає даних. Застосунок записує кожен день, коли ви його відкриваєте.'),
                style: body(15.5, color: p.muted),
              )
            else ...[
              Row(children: [
                Expanded(child: _Total(title: tr('За 7 днів'), s: summarize(h, today, 7))),
                const SizedBox(width: 12),
                Expanded(child: _Total(title: tr('За 30 днів'), s: summarize(h, today, 30))),
              ]),
              const SizedBox(height: 28),
              Text(tr('БЕЗ СВІТЛА ПО ДНЯХ'), style: label(p.muted)),
              const SizedBox(height: 14),
              _Bars(history: h, today: today),
              const SizedBox(height: 20),
              Text(
                tr(
                    'Рахуємо за графіком обленерго, а не за фактичними відключеннями. День записується, коли ви відкриваєте застосунок.'),
                style: body(13, color: p.muted, height: 1.45),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Total extends StatelessWidget {
  const _Total({required this.title, required this.s});
  final String title;
  final StatsSummary s;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: p.line),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title.toUpperCase(), style: label(p.muted)),
        const SizedBox(height: 8),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(formatDuration(s.totalSeconds), style: display(24, color: p.ink)),
        ),
        const SizedBox(height: 6),
        Text(
          tr('≈ {0} на день', [formatDuration(s.averagePerDay.round())]),
          style: body(13, color: p.muted),
        ),
        Text(
          tr('відключення {0} з {1} днів', [s.daysWithOutages, s.daysWithData]),
          style: body(13, color: p.muted),
        ),
      ]),
    );
  }
}

/// Стовпчики за останні 14 днів (висота — години без світла).
class _Bars extends StatelessWidget {
  const _Bars({required this.history, required this.today});
  final Map<int, int> history;
  final int today;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    const days = 14;
    final values = [
      for (var i = days - 1; i >= 0; i--) (today - i * 86400, valueNear(history, today - i * 86400)),
    ];
    final maxV = values.map((v) => v.$2 ?? 0).fold<int>(4 * 3600, (a, b) => b > a ? b : a);
    return SizedBox(
      height: 170,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final (day, v) in values)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2.5),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (v != null && v > 0)
                      FittedBox(
                        child: Text(
                          (v / 3600).toStringAsFixed(v % 3600 == 0 ? 0 : 1),
                          style: numbers(10, color: p.muted),
                        ),
                      ),
                    const SizedBox(height: 4),
                    Container(
                      height: v == null ? 4 : 4 + 120 * v / maxV,
                      decoration: BoxDecoration(
                        color: v == null
                            ? p.line
                            : day == today
                                ? p.light
                                : p.dark,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text('${toKyiv(day).day}',
                        style: numbers(10.5,
                            weight: day == today ? FontWeight.w700 : FontWeight.w400,
                            color: day == today ? p.ink : p.muted)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
