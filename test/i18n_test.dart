import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:svitlo_ua/i18n.dart';
import 'package:svitlo_ua/i18n_strings.dart';

/// Кожен рядок інтерфейсу, обгорнутий у tr('…'), має переклади всіма мовами.
void main() {
  test('усі рядки tr() перекладено', () {
    final missing = <String>[];
    final keyRe = RegExp(r"tr\(\s*'((?:[^'\\]|\\.)*)'");
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) {
      if (!f.path.endsWith('.dart') || f.path.endsWith('i18n_strings.dart')) continue;
      for (final m in keyRe.allMatches(f.readAsStringSync())) {
        // Ключ у вихідному коді — Dart-літерал: \n у ньому означає перенос рядка.
        final key = m[1]!.replaceAll(r'\n', '\n');
        if (!translations.containsKey(key)) missing.add('${f.path}: $key');
      }
    }
    expect(missing, isEmpty);
    for (final e in translations.entries) {
      expect(e.value.length, AppLang.values.length - 1, reason: e.key);
      expect(e.value.every((v) => v.isNotEmpty), isTrue, reason: e.key);
      // Ті самі місця {0}, {1}… в перекладі, що й в оригіналі.
      final ph = RegExp(r'\{\d\}').allMatches(e.key).map((m) => m[0]).toSet();
      for (final v in e.value) {
        expect(RegExp(r'\{\d\}').allMatches(v).map((m) => m[0]).toSet(), ph, reason: '${e.key} → $v');
      }
    }
  });

  test('переклад з аргументами і дати', () {
    chosenLang = AppLang.en;
    expect(tr('увімкнуть о {0} · ще {1}', ['18:00', '2 h']), 'back on at 18:00 · 2 h left');
    expect(formatDayMonth(13, 10, 2), 'Tuesday, October 13');
    expect(formatHoursMinutes(2, 30), '2 h 30 min');
    chosenLang = AppLang.es;
    expect(formatDayMonth(13, 10, 2), 'martes, 13 de octubre');
    chosenLang = AppLang.uk;
    expect(tr('Світло є'), 'Світло є');
    expect(formatDayMonth(13, 10, 2), '13 жовтня, вівторок');
  });
}
