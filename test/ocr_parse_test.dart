import 'package:flutter_test/flutter_test.dart';
import 'package:svitlo_ua/i18n.dart';
import 'package:svitlo_ua/sources/common.dart';
import 'package:svitlo_ua/sources/ocr.dart';

/// Розкладка картинки Чернігівобленерго за 13.10.2026 (1200×1800):
/// 4 ряди × 3 колонки плиток, у кожній «1.1» і під нею 1–2 інтервали.
void main() {
  chosenLang = AppLang.uk;
  test('плитки ГПВ із картинки', () {
    const cols = [219.0, 603.0, 990.0];
    const rows = [309.0, 699.0, 1080.0, 1470.0];
    const data = {
      '1.1': ['13:30 - 17:00'],
      '1.2': ['13:30 - 17:00'],
      '2.1': ['08:00 - 10:00', '17:00 - 20:30'],
      '2.2': ['17:00 - 20:30'],
      '3.1': ['20:30 - 00:00'],
      '3.2': ['10:00 - 13:30', '20:30 - 22:00'],
      '4.1': ['10:00 - 13:30', '20:30 - 00:00'],
      '4.2': ['10:00 - 13:30', '20:30 - 00:00'],
      '5.1': ['06:00 - 08:00', '16:00 - 17:00'],
      '5.2': ['13:30 - 17:00'],
      '6.1': ['08:00 - 10:00', '17:00 - 20:30'],
      '6.2': ['08:00 - 10:00', '17:00 - 20:30'],
    };
    final lines = <OcrLine>[
      const OcrLine('ГРАФІК ПОГОДИННИХ ВІДКЛЮЧЕНЬ', 420, 90, 1110, 140),
      const OcrLine('13.10.2026', 640, 165, 860, 215),
    ];
    var i = 0;
    for (final e in data.entries) {
      final x = cols[i % 3], y = rows[i ~/ 3];
      lines.add(OcrLine(e.key, x - 40, y - 25, x + 40, y + 25));
      for (var k = 0; k < e.value.length; k++) {
        // Блискавка перед часом розпізнається як сміття.
        final ty = y + 110 + k * 60.0 - (e.value.length == 1 ? 0 : 30);
        lines.add(
            OcrLine('4 ${e.value[k]}', x - 130, ty - 20, x + 130, ty + 20));
      }
      i++;
    }
    lines.shuffle();

    final (day, q) = parseTileSchedule(lines);
    expect(day, kyivMidnight(2026, 10, 13));
    expect(q.length, 12);
    String fmt(String k) => q[k]!.map((s) => '${s.from}-${s.to}').join(',');
    expect(fmt('GPV2.1'), '480-600,1020-1230');
    expect(fmt('GPV3.1'), '1230-0'); // до 00:00 = кінець доби
    expect(fmt('GPV5.1'), '360-480,960-1020');
    expect(fmt('GPV6.2'), '480-600,1020-1230');
    expect(
        slotsFromSpans(q['GPV3.1']!).sublist(41).every((p) => p.name == 'off'),
        isTrue);
  });
}
