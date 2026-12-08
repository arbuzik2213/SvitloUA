import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:share_plus/share_plus.dart';

import 'i18n.dart';
import 'models.dart';
import 'places.dart';
import 'sources/common.dart';

/// Відключення черги місця на сьогодні й завтра: (день, проміжки).
List<(int, List<PowerInterval>)> _days(Place place, RegionSchedule s, int now) {
  final q = place.address?.queue;
  if (q == null || !s.queueNames.containsKey(q)) return const [];
  final intervals = s.intervalsFor(q);
  return [
    for (final day in s.sortedDays)
      if (day + 86400 > now)
        (
          day,
          intervals
              .where((iv) => iv.power != Power.on && iv.start < day + 86400 && iv.end > day)
              .toList(),
        ),
  ];
}

String _range(PowerInterval iv, int day) {
  final end = iv.end >= day + 86400 ? '24:00' : kyivTime(iv.end);
  return '${kyivTime(iv.start < day ? day : iv.start)}–$end';
}

/// Текст для месенджера:
///   Дім · черга 3.1
///   Сьогодні, 13 жовтня: 08:00–10:00, 18:00–20:00
///   Завтра, 14 жовтня: без відключень
String scheduleText(Place place, RegionSchedule s, {int? now}) {
  final n = now ?? DateTime.now().millisecondsSinceEpoch ~/ 1000;
  final q = place.address?.queue;
  final lines = <String>[
    q == null ? place.name : '${place.name} · ${tr('черга {0}', [queueShort(q)])}',
  ];
  final days = _days(place, s, n);
  if (days.isEmpty) lines.add(tr('відключень не заплановано'));
  for (final (day, ivs) in days) {
    final word = day == kyivToday(n)
        ? tr('Сьогодні')
        : day > kyivToday(n)
            ? tr('Завтра')
            : '';
    final head = [if (word.isNotEmpty) word, kyivDate(day)].join(', ');
    final body = ivs.isEmpty
        ? tr('без відключень')
        : ivs.map((iv) => _range(iv, day) + (iv.power == Power.maybe ? ' (${tr('можливо')})' : '')).join(', ');
    lines.add('$head: $body');
  }
  lines.add('— ${tr('Є Світло')}');
  return lines.join('\n');
}

String _icsTime(int unix) {
  final t = DateTime.fromMillisecondsSinceEpoch(unix * 1000, isUtc: true);
  String two(int v) => v.toString().padLeft(2, '0');
  return '${t.year}${two(t.month)}${two(t.day)}T${two(t.hour)}${two(t.minute)}00Z';
}

String _icsEscape(String s) =>
    s.replaceAll('\\', '\\\\').replaceAll(';', '\\;').replaceAll(',', '\\,').replaceAll('\n', '\\n');

/// Календар (.ics) з усіма відключеннями місця; у кожній події — нагадування
/// за 30 хв.
String buildIcs(Place place, RegionSchedule s, {int? now}) {
  final n = now ?? DateTime.now().millisecondsSinceEpoch ~/ 1000;
  final q = place.address?.queue;
  final out = <String>[
    'BEGIN:VCALENDAR',
    'VERSION:2.0',
    'PRODID:-//Svitlo//UA',
    'CALSCALE:GREGORIAN',
    'METHOD:PUBLISH',
  ];
  for (final (_, ivs) in _days(place, s, n)) {
    for (final iv in ivs) {
      if (iv.end <= n) continue;
      final title = '${tr('Світла немає')} · ${place.name}';
      out.addAll([
        'BEGIN:VEVENT',
        'UID:svitlo-${place.id}-${iv.start}@svitlo',
        'DTSTAMP:${_icsTime(n)}',
        'DTSTART:${_icsTime(iv.start)}',
        'DTEND:${_icsTime(iv.end)}',
        'SUMMARY:${_icsEscape(iv.power == Power.maybe ? '${tr('Можливо вимкнуть')} · ${place.name}' : title)}',
        if (q != null) 'DESCRIPTION:${_icsEscape(tr('черга {0}', [queueShort(q)]))}',
        'BEGIN:VALARM',
        'TRIGGER:-PT30M',
        'ACTION:DISPLAY',
        'DESCRIPTION:${_icsEscape(title)}',
        'END:VALARM',
        'END:VEVENT',
      ]);
    }
  }
  out.add('END:VCALENDAR');
  return '${out.join('\r\n')}\r\n';
}

/// Кількість подій у календарі (щоб не ділитися порожнім файлом).
int icsEventCount(String ics) => 'BEGIN:VEVENT'.allMatches(ics).length;

Rect? _origin(BuildContext context) {
  final box = context.findRenderObject() as RenderBox?;
  return box == null ? null : box.localToGlobal(Offset.zero) & box.size;
}

Future<void> shareScheduleText(BuildContext context, Place place, RegionSchedule s) =>
    SharePlus.instance.share(ShareParams(
      text: scheduleText(place, s),
      sharePositionOrigin: _origin(context),
    ));

/// Ділиться файлом .ics: на iPhone його відкриває «Календар», на Android —
/// Google Календар чи інший календар.
Future<void> shareCalendar(BuildContext context, Place place, RegionSchedule s) async {
  final ics = buildIcs(place, s);
  final file = File('${Directory.systemTemp.path}/svitlo-${place.id}.ics');
  await file.writeAsString(ics);
  if (!context.mounted) return;
  await SharePlus.instance.share(ShareParams(
    files: [XFile(file.path, mimeType: 'text/calendar')],
    subject: '${tr('Графік')} · ${place.name}',
    sharePositionOrigin: _origin(context),
  ));
}
