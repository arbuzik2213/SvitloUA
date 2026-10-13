import 'package:flutter_test/flutter_test.dart';
import 'package:svitlo_ua/i18n.dart';
import 'package:svitlo_ua/address.dart';
import 'package:svitlo_ua/places.dart';
import 'package:svitlo_ua/reminders.dart';
import 'package:svitlo_ua/sources/common.dart';

void main() {
  chosenLang = AppLang.uk;
  test('нагадування за 1 год, 30 хв, 10 хв і в момент відключення', () {
    final day = kyivToday();
    final s = scheduleFromSpans({
      day: {
        'GPV3.1': [const Span(600, 720), const Span(1080, 1200)],
      },
      day + 86400: {
        'GPV3.1': [const Span(480, 600)],
      },
    }, source: 't');
    const place = Place(
      id: 'a',
      name: 'Дім',
      oblastId: 'kyiv',
      address: SavedAddress(oblastId: 'kyiv', path: [], queue: 'GPV3.1'),
    );
    // Зараз 11:00: перше відключення (10:00-12:00) вже йде.
    final now = day + 11 * 3600;
    String hm(int at) {
      final m = (at - day) ~/ 60;
      return '${m ~/ 60}:${(m % 60).toString().padLeft(2, '0')}';
    }

    final r = planReminders([(place, s)],
        now: now, leads: {60, 30, 10, 0}, whenBack: true);
    expect(r.map((x) => hm(x.at)).toList(), [
      '12:00', // світло повернуть
      '17:00', '17:30', '17:50', '18:00', // за 1 год, 30 хв, 10 хв і в момент
      '20:00', // повернуть
      '31:00', '31:30', '31:50', '32:00', // завтра до 08:00
      '34:00', // завтра повернуть о 10:00
    ]);
    expect(r[1].title, '⏳ Дім: через 1 годину вимкнуть світло');
    expect(r[3].title, '⏳ Дім: через 10 хв вимкнуть світло');
    expect(r[4].title, '🔌 Дім: вимикають світло');
    expect(r[1].body, '18:00–20:00 · 2 год без світла');
    expect(r[1].subtitle, 'Дім · черга 3.1');
    expect(r[0].details, contains('Далі сьогодні: 18:00–20:00'));
    expect(r.map((x) => x.id).toSet().length, r.length);

    final only30 =
        planReminders([(place, s)], now: now, leads: {30}, whenBack: false);
    expect(only30.map((x) => hm(x.at)).toList(), ['17:30', '31:30']);
  });
}
