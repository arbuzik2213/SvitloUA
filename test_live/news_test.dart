// ignore_for_file: avoid_print, invalid_use_of_visible_for_testing_member
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:svitlo_ua/models.dart';
import 'package:svitlo_ua/sources/news.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => HttpOverrides.global = null);
  for (final id in ['vinnytsia', 'kirovohrad', 'kherson']) {
    test(id, () async {
      final news = await fetchNews(id);
      print('[$id] ${news.length} повідомлень');
      for (final n in news.take(4)) {
        print('   ${n.date == null ? '—' : kyivDate(n.date!)} | ${n.title}');
      }
      expect(news, isNotEmpty);
      final text = await fetchArticle(news.first.url);
      print('   текст: ${text.length} симв.: ${text.replaceAll('\n', ' ').substring(0, text.length.clamp(0, 160))}');
      expect(text.length, greaterThan(50));
      final s = await scheduleFromNews(news);
      print('   графік у повідомленнях: ${s.length} днів');
    }, timeout: const Timeout(Duration(minutes: 2)));
  }
}
