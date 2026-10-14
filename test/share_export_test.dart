import 'package:flutter_test/flutter_test.dart';
import 'package:svitlo_ua/address.dart';
import 'package:svitlo_ua/i18n.dart';
import 'package:svitlo_ua/places.dart';
import 'package:svitlo_ua/share_export.dart';
import 'package:svitlo_ua/sources/common.dart';

void main() {
  chosenLang = AppLang.uk;
  final day = kyivMidnight(2026, 10, 13);
  final s = scheduleFromSpans({
    day: {'GPV3.1': [const Span(480, 600), const Span(1080, 1200)]},
    day + 86400: {'GPV3.1': <Span>[]},
  }, source: 't', today: day);
  const place = Place(
    id: 'a',
    name: 'Дім',
    oblastId: 'kyiv',
    address: SavedAddress(oblastId: 'kyiv', path: [], queue: 'GPV3.1'),
  );

  test('текст для месенджера', () {
    final t = scheduleText(place, s, now: day + 3600);
    expect(t, contains('Дім · черга 3.1'));
    expect(t, contains('13 жовтня, вівторок: 08:00–10:00, 18:00–20:00'));
    expect(t, contains('14 жовтня, середа: без відключень'));
  });

  test('календар .ics', () {
    final ics = buildIcs(place, s, now: day + 3600);
    expect(icsEventCount(ics), 2);
    // 08:00 за Києвом (UTC+3) = 05:00 UTC
    expect(ics, contains('DTSTART:20261013T050000Z'));
    expect(ics, contains('DTEND:20261013T070000Z'));
    expect(ics, contains('TRIGGER:-PT30M'));
    // Те, що вже минуло, у календар не потрапляє.
    expect(icsEventCount(buildIcs(place, s, now: day + 11 * 3600)), 1);
  });
}
