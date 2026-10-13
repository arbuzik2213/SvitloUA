import 'dart:ui' show PlatformDispatcher;

import 'i18n_strings.dart';

/// Мови інтерфейсу. Українська — основна (ключі перекладів — українські рядки).
enum AppLang {
  uk('Українська'),
  en('English'),
  es('Español'),
  pl('Polski'),
  de('Deutsch');

  const AppLang(this.nativeName);
  final String nativeName;
}

/// Обрана мова: null — як у системі.
AppLang? chosenLang;

/// Поточна мова з урахуванням системної.
AppLang get currentLang {
  if (chosenLang != null) return chosenLang!;
  final code = PlatformDispatcher.instance.locale.languageCode;
  return AppLang.values.where((l) => l.name == code).firstOrNull ?? AppLang.uk;
}

/// Переклад рядка. [uk] — український текст (він же ключ), {0}, {1}… —
/// місця для [args].
String tr(String uk, [List<Object?> args = const []]) {
  final lang = currentLang;
  var s = uk;
  if (lang != AppLang.uk) {
    final row = translations[uk];
    final v = row == null ? null : row[lang.index - 1];
    if (v != null && v.isNotEmpty) s = v;
  }
  for (var i = 0; i < args.length; i++) {
    s = s.replaceAll('{$i}', '${args[i]}');
  }
  return s;
}

// ---------------------------------------------------------------------------
// Дати й тривалості

const _weekdays = {
  AppLang.uk: ['понеділок', 'вівторок', 'середа', 'четвер', 'пʼятниця', 'субота', 'неділя'],
  AppLang.en: ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'],
  AppLang.es: ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'],
  AppLang.pl: ['poniedziałek', 'wtorek', 'środa', 'czwartek', 'piątek', 'sobota', 'niedziela'],
  AppLang.de: ['Montag', 'Dienstag', 'Mittwoch', 'Donnerstag', 'Freitag', 'Samstag', 'Sonntag'],
};

const _months = {
  AppLang.uk: ['січня', 'лютого', 'березня', 'квітня', 'травня', 'червня', 'липня', 'серпня',
    'вересня', 'жовтня', 'листопада', 'грудня'],
  AppLang.en: ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August',
    'September', 'October', 'November', 'December'],
  AppLang.es: ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto',
    'septiembre', 'octubre', 'noviembre', 'diciembre'],
  AppLang.pl: ['stycznia', 'lutego', 'marca', 'kwietnia', 'maja', 'czerwca', 'lipca', 'sierpnia',
    'września', 'października', 'listopada', 'grudnia'],
  AppLang.de: ['Januar', 'Februar', 'März', 'April', 'Mai', 'Juni', 'Juli', 'August',
    'September', 'Oktober', 'November', 'Dezember'],
};

/// «12 жовтня, понеділок» / «Monday, October 12» / «lunes, 12 de octubre»…
String formatDayMonth(int day, int month, int weekday, {int? year}) {
  final l = currentLang;
  final wd = _weekdays[l]![weekday - 1];
  final mo = _months[l]![month - 1];
  final y = year == null ? '' : ' $year';
  return switch (l) {
    AppLang.en => year == null ? '$wd, $mo $day' : '$mo $day, $year',
    AppLang.es => year == null ? '$wd, $day de $mo' : '$day de $mo de $year',
    AppLang.de => year == null ? '$wd, $day. $mo' : '$day. $mo$y',
    AppLang.pl => year == null ? '$wd, $day $mo' : '$day $mo$y',
    AppLang.uk => year == null ? '$day $mo, $wd' : '$day $mo$y',
  };
}

/// «2 год 30 хв» / «2 h 30 min».
String formatHoursMinutes(int h, int m) {
  final (hu, mu) = switch (currentLang) {
    AppLang.uk => ('год', 'хв'),
    AppLang.pl => ('godz.', 'min'),
    AppLang.de => ('Std.', 'Min.'),
    _ => ('h', 'min'),
  };
  if (h == 0) return '$m $mu';
  if (m == 0) return '$h $hu';
  return '$h $hu $m $mu';
}
