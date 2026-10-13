import 'package:flutter_test/flutter_test.dart';
import 'package:svitlo_ua/stats.dart';
import 'package:svitlo_ua/sources/common.dart';

void main() {
  test('підсумок за 7 днів', () {
    final today = kyivMidnight(2026, 10, 13);
    final h = {
      today: 4 * 3600,
      today - 86400: 0,
      today - 2 * 86400: 6 * 3600,
      today - 10 * 86400: 8 * 3600, // поза тижнем
    };
    final w = summarize(h, today, 7);
    expect(w.totalSeconds, 10 * 3600);
    expect(w.daysWithData, 3);
    expect(w.daysWithOutages, 2);
    expect(summarize(h, today, 30).totalSeconds, 18 * 3600);
    // Перехід на зимовий час: доба триває 25 год, ключ зсувається на годину.
    expect(valueNear(h, today - 2 * 86400 + 3600), 6 * 3600);
  });
}
