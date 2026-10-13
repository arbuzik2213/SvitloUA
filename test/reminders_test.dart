import 'package:flutter_test/flutter_test.dart';
import 'package:svitlo_ua/address.dart';
import 'package:svitlo_ua/places.dart';
import 'package:svitlo_ua/reminders.dart';
import 'package:svitlo_ua/sources/common.dart';

void main() {
  test('нагадування за 30 хв до відключень', () {
    final day = kyivToday();
    final s = scheduleFromSpans({
      day: {'GPV3.1': [const Span(600, 720), const Span(1080, 1200)]},
      day + 86400: {'GPV3.1': [const Span(480, 600)]},
    }, source: 't');
    const place = Place(
      id: 'a',
      name: 'Дім',
      oblastId: 'kyiv',
      address: SavedAddress(oblastId: 'kyiv', path: [], queue: 'GPV3.1'),
    );
    // Зараз 11:00: перше відключення (10:00-12:00) вже йде.
    final now = day + 11 * 3600;
    final r = planReminders([(place, s)], now: now, leadMinutes: 30, whenBack: true);
    expect(r.map((x) => (x.at - day) ~/ 60).toList(), [
      12 * 60, // світло повернуть о 12:00
      17 * 60 + 30, // за 30 хв до 18:00
      20 * 60, // повернуть о 20:00
      24 * 60 + 7 * 60 + 30, // завтра за 30 хв до 08:00
      24 * 60 + 10 * 60, // завтра повернуть о 10:00
    ]);
    expect(r[1].title, 'Дім: о 18:00 вимкнуть світло');
    expect(r.map((x) => x.id).toSet().length, r.length);

    final noBack = planReminders([(place, s)], now: now, leadMinutes: 60, whenBack: false);
    expect(noBack.length, 2);
  });
}
