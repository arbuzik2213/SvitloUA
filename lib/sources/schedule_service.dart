import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../address.dart';
import '../i18n.dart';
import '../models.dart';
import '../regions.dart';
import 'common.dart';
import 'dtek_bridge.dart';
import 'news.dart';
import 'regional.dart';
import 'yasno.dart';

class LoadResult {
  final RegionSchedule schedule;

  /// true — мережі немає, показуємо останні збережені дані.
  final bool fromCache;

  /// Поточне аварійне чи планове відключення саме цього будинку.
  final String? notice;

  /// Останні повідомлення обленерго (для областей без опублікованого графіка).
  final List<NewsItem> news;

  /// Екстрені (аварійні) відключення: графіки зараз можуть не діяти.
  final String? emergency;

  const LoadResult(this.schedule,
      {this.fromCache = false, this.notice, this.news = const [], this.emergency});

  LoadResult withEmergency(String? e) => LoadResult(schedule,
      fromCache: fromCache, notice: notice, news: news, emergency: e);
}

final _emergencyWords = RegExp(r'екстрен|аварійн\p{L}* відключ|\(ГАВ\)|графік\p{L}*( \S+){0,3} не ді', caseSensitive: false, unicode: true);

/// Чи йдеться в тексті про екстрені / аварійні відключення.
bool mentionsEmergency(String text) =>
    _emergencyWords.hasMatch(text) && !_endedWords.hasMatch(text);

/// «Екстрені відключення скасовано / припинено / завершено».
final _endedWords = RegExp(r'скасован|припинен|завершен|відмінен|більше не (діють|застосов)',
    caseSensitive: false, unicode: true);

/// Завантажує графік для адреси: основне джерело → дзеркало → кеш.
class ScheduleService {
  final _yasno = YasnoApi(client: Net.client);

  /// Підміна даних для скриншотів магазину (лише в тестах).
  static Future<LoadResult> Function(Oblast, SavedAddress?)? debugLoad;

  /// Графік і, окремо, чи діють зараз екстрені відключення.
  Future<LoadResult> load(Oblast oblast, SavedAddress? address) async {
    if (debugLoad != null) return debugLoad!(oblast, address);
    final r = await _loadSchedule(oblast, address);
    // Сторінка DTEK уже відкрита після графіка — повідомлення читаємо миттєво.
    final dtek = r.fromCache ? null : await _dtekAttention(oblast);
    final parts = <String>[
      if (r.emergency != null) r.emergency!,
      if (dtek != null) dtek,
      if (r.notice != null && mentionsEmergency(r.notice!)) r.notice!,
      for (final n in r.news)
        if (n.date != null &&
            DateTime.now().millisecondsSinceEpoch ~/ 1000 - n.date! < 4 * 3600 &&
            mentionsEmergency(n.title))
          n.title,
    ];
    return parts.isEmpty ? r : r.withEmergency(parts.toSet().join('\n\n'));
  }

  /// Термінове повідомлення на сторінці відключень DTEK.
  Future<String?> _dtekAttention(Oblast oblast) async {
    final url = oblast.dtekUrl;
    if (oblast.kind != RegionKind.dtek || url == null || !DtekBridge.supported) return null;
    try {
      final t = await DtekBridge.instance.attention(url).timeout(const Duration(seconds: 20));
      return t != null && mentionsEmergency(t) ? t : null;
    } catch (_) {
      return null;
    }
  }

  Future<LoadResult> _loadSchedule(Oblast oblast, SavedAddress? address) async {
    final errors = <String>[];
    final dso =
        address?.path.map((o) => o.extra['dso']).whereType<int>().firstOrNull ??
            oblast.yasnoDsos.firstOrNull;
    final cacheKey = 'sched3_${oblast.id}_${dso ?? ''}_${address?.queue ?? ''}';

    Future<LoadResult> ok(RegionSchedule s, {String? notice, String? emergency}) async {
      await _save(cacheKey, s);
      return LoadResult(s, notice: notice, emergency: emergency);
    }

    switch (oblast.kind) {
      case RegionKind.yasno:
        try {
          final raw = await _yasno.scheduleRaw(oblast, dso!);
          return await ok(parseYasnoSchedule(raw),
              emergency: yasnoEmergency(raw, address?.queue)
                  ? tr('Екстрені відключення: Yasno повідомляє, що графіки зараз не діють. Світло можуть вимикати без попередження.')
                  : null);
        } catch (e) {
          errors.add('Yasno: $e');
        }
      case RegionKind.dtek:
        if (DtekBridge.supported) {
          try {
            final raw = await DtekBridge.instance.schedule(oblast.dtekUrl!);
            return await ok(
              _parseDtek(raw,
                  Uri.parse(oblast.dtekUrl!).host.replaceFirst('www.', '')),
              notice: await _dtekNotice(oblast, address),
            );
          } catch (e) {
            errors.add('сайт DTEK: $e');
          }
        }
      case RegionKind.native:
        final p = regionalProvider(oblast.id);
        if (p != null && address != null) {
          String? notice;
          try {
            notice = await p.notice(address);
          } catch (_) {}
          if (!oblast.schedule) {
            return LoadResult(
              RegionSchedule(
                queueNames: const {},
                days: const {},
                updated: '',
                today: kyivToday(),
                source: Uri.parse(oblast.webUrl).host,
              ),
              notice: notice,
            );
          }
          if (hasNewsFeed(oblast.id)) {
            try {
              final news = await fetchNews(oblast.id);
              final sched = scheduleFromSpans(await scheduleFromNews(news),
                  source: 'повідомлення ${oblast.company}');
              await _save(cacheKey, sched);
              return LoadResult(sched, notice: notice, news: news);
            } catch (e) {
              errors.add('${Uri.parse(oblast.webUrl).host}: $e');
            }
          } else {
            try {
              return await ok(await p.schedule(address), notice: notice);
            } catch (e) {
              errors.add('${Uri.parse(oblast.webUrl).host}: $e');
            }
          }
        }
      case RegionKind.web:
        break;
    }

    // Дзеркало містить дані DTEK; для ЦЕК (Yasno dso 303) воно не підходить.
    if (oblast.mirrorUrl != null && dso != 303) {
      try {
        final json = await Net.json(oblast.mirrorUrl!) as Map<String, dynamic>;
        return await ok(_parseDtek(
          {'fact': json['fact'], 'preset': json['preset']},
          'DTEK через outage-data-ua',
        ));
      } catch (e) {
        errors.add('дзеркало: $e');
      }
    }

    final cached = await _load(cacheKey);
    if (cached != null) return LoadResult(cached, fromCache: true);

    throw Exception('Не вдалося завантажити графік.\n${errors.join('\n')}');
  }

  /// DTEK повертає для будинку поточне відключення: тип і час.
  Future<String?> _dtekNotice(Oblast oblast, SavedAddress? a) async {
    if (a == null || a.path.length < 3) return null;
    try {
      final houses = await DtekBridge.instance
          .houses(oblast.dtekUrl!, a.path[0].id, a.path[1].id);
      final h = houses[a.path.last.id];
      final type = '${h?['sub_type'] ?? ''}'.trim();
      if (type.isEmpty) return null;
      final start = '${h?['start_date'] ?? ''}'.trim();
      final end = '${h?['end_date'] ?? ''}'.trim();
      return [
        type,
        if (start.isNotEmpty) 'з $start',
        if (end.isNotEmpty) 'орієнтовно до $end',
      ].join('\n');
    } catch (_) {
      return null;
    }
  }

  RegionSchedule _parseDtek(Map<String, dynamic> raw, String source) {
    final fact = raw['fact'];
    if (fact is! Map) throw Exception('невідомий формат даних');
    final preset = raw['preset'];
    return RegionSchedule.fromDtek(
      Map<String, dynamic>.from(fact),
      preset is Map ? Map<String, dynamic>.from(preset) : null,
      source: source,
    );
  }

  Future<void> _save(String key, RegionSchedule s) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, jsonEncode(s.toJson()));
  }

  Future<RegionSchedule?> _load(String key) async {
    final prefs = await SharedPreferences.getInstance();
    final s = prefs.getString(key);
    if (s == null) return null;
    try {
      return RegionSchedule.fromJson(jsonDecode(s) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }
}
