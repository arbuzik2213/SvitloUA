import 'common.dart';

/// Повідомлення обленерго (новина, попередження).
class NewsItem {
  final String title;
  final String url;

  /// Дата публікації (північ за Києвом), якщо вдалося знайти.
  final int? date;
  const NewsItem(this.title, this.url, this.date);

  Map<String, dynamic> toJson() => {'title': title, 'url': url, 'date': date};
  factory NewsItem.fromJson(Map<String, dynamic> j) =>
      NewsItem('${j['title']}', '${j['url']}', (j['date'] as num?)?.toInt());
}

class _Feed {
  final String list;
  final String base;

  /// Посилання на статтю у списку (група 1 — шлях).
  final RegExp link;

  /// Дата стоїть перед посиланням (Вінниця, Херсон), а не після (Кіровоград).
  final bool dateBefore;
  const _Feed(this.list, this.base, this.link, {this.dateBefore = true});
}

final _feeds = <String, _Feed>{
  'vinnytsia': _Feed('https://www.voe.com.ua/news', 'https://www.voe.com.ua',
      RegExp(r'href="(/news/[^"#?]+)"')),
  'kirovohrad': _Feed('https://kiroe.com.ua/warning', 'https://kiroe.com.ua/',
      RegExp(r'href="((?:news|warning)/[^"#?]+)"'),
      dateBefore: false),
  'kherson': _Feed('https://ksoe.com.ua/company/news/', 'https://ksoe.com.ua',
      RegExp(r'href="(/company/news/[^"#?\s]+/)\s*"')),
};

bool hasNewsFeed(String oblastId) => _feeds.containsKey(oblastId);

/// Останні повідомлення обленерго — зі списку на їхньому сайті.
Future<List<NewsItem>> fetchNews(String oblastId) async {
  final f = _feeds[oblastId];
  if (f == null) return const [];
  final html = await Net.text(f.list);
  final seen = <String>{};
  final items = <NewsItem>[];
  for (final m in f.link.allMatches(html)) {
    final path = m[1]!;
    if (seen.contains(path)) continue;
    final after =
        html.substring(m.start, (m.start + 1500).clamp(0, html.length));
    // Заголовок — лише всередині цього посилання: текст або title="…" картинки.
    final close = after.indexOf('</a>');
    final anchor = close > 0 ? after.substring(0, close) : after;
    final anchorText = cellText(anchor.substring(anchor.indexOf('>') + 1));
    // Картка-посилання (Кіровоград): чистий заголовок — у title="…".
    final attr =
        cellText(RegExp(r'title="([^"]{8,})"').firstMatch(anchor)?[1] ?? '');
    final title = attr.isNotEmpty ? attr : anchorText;
    // Дата всередині картки: «24.08.2026 | Новини».
    final cardDate = RegExp(r'\b\d{2}\.\d{2}\.\d{4}\b').firstMatch(anchorText);
    final titleEnd = close > 0 ? close : anchor.length;
    // Посилання-картинка без тексту: заголовок буде в наступному посиланні.
    if (title.length < 8) continue;
    seen.add(path);
    // Дата: одразу після заголовка (Кіровоград) або перед посиланням (Вінниця).
    final tail = cellText(
        after.substring(titleEnd, (titleEnd + 500).clamp(0, after.length)));
    final before = cellText(
        html.substring((m.start - 350).clamp(0, html.length), m.start));
    final afterDate = findKyivDate(tail.substring(0, tail.length.clamp(0, 60)));
    final date = cardDate != null
        ? findKyivDate(cardDate[0]!)
        : f.dateBefore
            ? (_lastDate(before) ?? afterDate)
            : (afterDate ?? _lastDate(before));
    final url = path.startsWith('http')
        ? path
        : '${f.base}${path.startsWith('/') || f.base.endsWith('/') ? '' : '/'}$path';
    items.add(NewsItem(htmlUnescape(title), url, date));
  }
  // Новіші вище; без дати — у порядку сайту.
  final dated = items.where((i) => i.date != null).toList()
    ..sort((a, b) => b.date!.compareTo(a.date!));
  return [...dated, ...items.where((i) => i.date == null)].take(15).toList();
}

/// Остання дата в тексті (та, що найближча до посилання).
int? _lastDate(String text) {
  final all = RegExp(
          r'\d{1,2}[.\-/]\d{1,2}[.\-/]\d{4}|\d{1,2}\s+[а-яіїєґʼ]+,?\s+\d{4}|[A-Z][a-z]+\s+\d{1,2},\s+\d{4}')
      .allMatches(text)
      .toList();
  if (all.isEmpty) return null;
  final d = all.last[0]!;
  return _englishDate(d) ?? findKyivDate(d.replaceAll(',', ''));
}

const _enMonths = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December'
];

/// «July 1, 2026» (сайт Херсонобленерго).
int? _englishDate(String s) {
  final m = RegExp(r'([A-Z][a-z]+)\s+(\d{1,2}),\s+(\d{4})').firstMatch(s);
  if (m == null) return null;
  final month = _enMonths.indexOf(m[1]!) + 1;
  if (month == 0) return null;
  return kyivMidnight(int.parse(m[3]!), month, int.parse(m[2]!));
}

/// Текст статті: усі змістовні абзаци сторінки.
Future<String> fetchArticle(String url) async {
  final html = (await Net.text(url)).replaceAll(
      RegExp(r'<(script|style|noscript)[\s\S]*?</\1>', caseSensitive: false),
      ' ');
  final main =
      RegExp(r'<(article|main)[\s\S]*?</\1>').firstMatch(html)?[0] ?? html;
  List<String> grab(String tags) => [
        for (final m
            in RegExp('<($tags)[^>]*>([\\s\\S]*?)</\\1>').allMatches(main))
          cellText(m[2]!),
      ].where((t) => t.length > 25 && !t.contains('©')).toSet().toList();
  // Звичайні абзаци; пункти списків — лише якщо абзаців майже немає (меню сайту теж <li>).
  var paras = grab('p');
  if (paras.join().length < 200) paras = grab('p|li|h2|h3');
  // Найнадійніше: текст після заголовка статті <h1> до службових блоків сайту.
  final h1 = RegExp(r'</h1>', caseSensitive: false).firstMatch(html);
  if (h1 != null) {
    var body = htmlToText(html.substring(h1.end));
    final stop = RegExp(
            r'^(Поділитись|Поділитися|Останні новини|Читайте також|Кол-центр|Соціальні мережі|Інші новини|Новини компанії)',
            multiLine: true)
        .firstMatch(body);
    if (stop != null) body = body.substring(0, stop.start);
    final lines = body.split('\n').where((l) => l.trim().length > 2).toList();
    final text = htmlUnescape(lines.join('\n\n')).trim();
    if (text.length > 120) return text;
  }
  return paras.join('\n\n');
}

/// Шукає графік у свіжих повідомленнях, де згадано ГПВ.
Future<Map<int, Map<String, List<Span>>>> scheduleFromNews(
    List<NewsItem> news) async {
  final today = kyivToday();
  final byDay = <int, Map<String, List<Span>>>{};
  final relevant = news.where((n) =>
      RegExp(r'ГПВ|погодинн|графік', caseSensitive: false).hasMatch(n.title) &&
      (n.date == null || n.date! >= today - 86400));
  for (final n in relevant.take(4)) {
    final text = await fetchArticle(n.url);
    final queues = parseQueueLines(text);
    if (queues.length < 6) continue;
    final day = findKyivDate(n.title) ?? n.date ?? today;
    if (day < today || byDay.containsKey(day)) continue;
    byDay[day] = {for (final q in standardQueues) q: queues[q] ?? <Span>[]};
  }
  return byDay;
}
