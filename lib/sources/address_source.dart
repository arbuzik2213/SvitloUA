import '../address.dart';
import '../regions.dart';
import 'common.dart';
import 'dtek_bridge.dart';
import 'yasno.dart';

/// Один крок пошуку адреси.
class AddressLevel {
  final String title;
  final String placeholder;

  /// Скільки символів треба ввести, перш ніж шукати (0 — показати все одразу).
  final int minQuery;

  /// Будинки — плиткою.
  final bool grid;

  /// Пошуку немає: введений текст і є значенням (Волинь).
  final bool freeText;

  const AddressLevel(
    this.title,
    this.placeholder, {
    this.minQuery = 0,
    this.grid = false,
    this.freeText = false,
  });
}

const cityLevel = AddressLevel('Населений пункт', 'Назва міста чи села');
const streetLevel = AddressLevel('Вулиця', 'Назва вулиці');
const houseLevel = AddressLevel('Будинок', 'Номер будинку', grid: true);

/// Пошук адреси: ланцюжок рівнів, на останньому — черга будинку.
abstract class AddressSource {
  List<AddressLevel> get levels;

  /// Варіанти для рівня [level] з урахуванням уже обраних [chosen].
  Future<List<AddressOption>> options(
      int level, List<AddressOption> chosen, String query);

  /// Черга для повністю обраної адреси.
  Future<String?> queue(List<AddressOption> chosen);

  /// Пошук локальний (весь список уже є) — без затримки на введення.
  bool get isLocal => false;

  /// Підказка під час першого завантаження.
  String? get loadingHint => null;

  /// Черга, записана у варіанті будинку (більшість джерел так і віддають).
  static String? queueOf(AddressOption house) =>
      house.extra['queue'] as String?;
}

/// Будинки «2, 4, 10, 10А» — за числом, потім за рештою.
int compareHouses(String a, String b) {
  int n(String s) =>
      int.tryParse(RegExp(r'\d+').stringMatch(s) ?? '') ?? 1 << 30;
  final c = n(a).compareTo(n(b));
  return c != 0 ? c : a.compareTo(b);
}

/// Будинки, номер яких починається з введеного.
List<AddressOption> filterHouses(Iterable<AddressOption> list, String q) {
  final query = q.trim().toLowerCase();
  return list
      .where((h) => query.isEmpty || h.label.toLowerCase().startsWith(query))
      .toList()
    ..sort((a, b) => compareHouses(a.label, b.label));
}

/// Спершу точний збіг назви («Дніпро» → м. Дніпро, а не Верхньодніпровськ),
/// потім ті, що починаються з запиту, потім решта; міста — вище за села.
List<AddressOption> sortByRelevance(List<AddressOption> list, String query) {
  final q = query.trim().toLowerCase();
  String bare(String s) => s.toLowerCase().replaceFirst(
      RegExp(r'^(м\.|місто|смт\.?|с-ще|селище|с\.|вул\.|вулиця)\s*'), '');
  int rank(AddressOption o) {
    final l = o.label.toLowerCase();
    final name = bare(o.label);
    final kind = l.startsWith('м.') || l.startsWith('місто')
        ? 0
        : l.startsWith('смт')
            ? 1
            : 2;
    final match = name == q
        ? 0
        : name.startsWith(q)
            ? 1
            : 2;
    return match * 3 + kind;
  }

  return [...list]..sort((a, b) {
      final r = rank(a).compareTo(rank(b));
      return r != 0 ? r : a.label.compareTo(b.label);
    });
}

/// Розумний пошук для API, які шукають лише за точним шматком назви:
/// прибирає «вул./просп./бульвар…», шукає за найдовшим словом, решту слів
/// перевіряє в будь-якому порядку («Лесі Українки» → «Українки Лесі»),
/// і пробує російський варіант написання («Леси» → «Лесі»).
Future<List<AddressOption>> smartSearch(
  String input,
  Future<List<AddressOption>> Function(String q) fetch,
) async {
  final words = normalizeQuery(input)
      .split(' ')
      .where((w) => w.length >= 2)
      .toList()
    ..sort((a, b) => b.length.compareTo(a.length));
  if (words.isEmpty || words.first.length < 3) return const [];

  final key = words.first;
  final variants = {key, ...ruToUa(key)};
  final found = <String, AddressOption>{};
  for (final v in variants) {
    for (final o in await fetch(v)) {
      found.putIfAbsent(o.id, () => o);
    }
  }
  final rest = words.skip(1).toList();
  final all = found.values.toList();
  if (rest.isEmpty) return all;
  bool has(AddressOption o, String w) {
    final l = o.label.toLowerCase();
    return l.contains(w) || ruToUa(w).any(l.contains);
  }

  final exact = all.where((o) => rest.every((w) => has(o, w))).toList();
  return exact.isNotEmpty ? exact : all;
}

final _streetTypes = RegExp(
  r'(^|\s)(вулиця|вул|улица|ул|проспект|просп|пр-т|пр|провулок|пров|переулок|пер|'
  r'бульвар|бульв|бул|б-р|площа|пл|набережна|наб|шосе|майдан|узвіз|тупик|туп|'
  r'проїзд|місто|город|село|селище|смт|м|с|г)\.?(?=\s|$)',
  caseSensitive: false,
);

String normalizeQuery(String s) => s
    .toLowerCase()
    .replaceAll(RegExp(r'[.,;:()«»"]'), ' ')
    .replaceAll(_streetTypes, ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// Варіанти українського написання для російського слова:
/// «Украинки» → «Українки», «Леси» → «Лесі», «Победы» → «Победи».
Set<String> ruToUa(String s) {
  final base = s
      .replaceAll('ы', 'и')
      .replaceAll('э', 'е')
      .replaceAll('ё', 'е')
      .replaceAll('ъ', 'ʼ')
      // Після голосної російське «и» в українській — «ї»: Украина → Україна.
      .replaceAllMapped(RegExp('([аеоуяюі])и'), (m) => '${m[1]}ї');
  return {
    base,
    base.replaceAll('и', 'і'),
    // Закінчення «-ий/-ой» ↔ «-ий»: часто збігається, тож лише «и»→«і» у корені.
    base.replaceFirst('и', 'і'),
  };
}

// ---------------------------------------------------------------------------

class YasnoAddressSource extends AddressSource {
  YasnoAddressSource(this.oblast);
  final Oblast oblast;
  final _api = YasnoApi();

  @override
  late final List<AddressLevel> levels = [
    if (oblast.hasCities)
      const AddressLevel('Населений пункт', 'Наприклад: Дніпро',
          minQuery: 3),
    AddressLevel('Вулиця', 'Наприклад: Хрещатик',
        minQuery: oblast.hasCities ? 0 : 3),
    houseLevel,
  ];

  AddressOption? _city(List<AddressOption> c) =>
      oblast.hasCities ? c.first : null;

  @override
  Future<List<AddressOption>> options(
      int level, List<AddressOption> chosen, String q) async {
    final kind = oblast.hasCities ? level : level + 1;
    switch (kind) {
      case 0:
        return sortByRelevance(
            await smartSearch(q, (v) => _api.cities(oblast, v)), q);
      case 1:
        // Без запиту (Дніпропетровщина після вибору міста) — усі вулиці.
        if (normalizeQuery(q).isEmpty) {
          return _api.streets(oblast, _city(chosen), '');
        }
        return sortByRelevance(
            await smartSearch(
                q, (v) => _api.streets(oblast, _city(chosen), v)),
            normalizeQuery(q));
      default:
        return filterHouses(
            await _api.houses(oblast, _city(chosen), chosen.last, ''), q);
    }
  }

  @override
  Future<String?> queue(List<AddressOption> c) =>
      _api.queue(oblast, _city(c), c[c.length - 2], c.last);
}

class DtekAddressSource extends AddressSource {
  DtekAddressSource(this.oblast);
  final Oblast oblast;
  Map<String, List<String>>? _streets;
  final _houses = <String, Map<String, Map<String, dynamic>>>{};

  @override
  final levels = const [cityLevel, streetLevel, houseLevel];
  @override
  bool get isLocal => true;
  @override
  String get loadingHint => 'Завантажуємо адреси з сайту DTEK…';

  Future<Map<String, List<String>>> _all() async =>
      _streets ??= await DtekBridge.instance.streets(oblast.dtekUrl!);

  @override
  Future<List<AddressOption>> options(
      int level, List<AddressOption> chosen, String q) async {
    final all = await _all();
    switch (level) {
      case 0:
        final list = [for (final c in all.keys) AddressOption(c, c)];
        return sortByRelevance(filterBy(list, (o) => o.label, q), q)
            .take(80)
            .toList();
      case 1:
        final list = (all[chosen[0].id] ?? const <String>[]).toList();
        // Населений пункт без вулиць: DTEK зберігає порожній рядок.
        if (list.length == 1 && list.first.isEmpty) {
          return const [AddressOption('', 'Без вулиці')];
        }
        list.sort();
        return filterBy([for (final s in list) AddressOption(s, s)],
                (o) => o.label, q)
            .take(150)
            .toList();
      default:
        final key = '${chosen[0].id}|${chosen[1].id}';
        final data = _houses[key] ??= await DtekBridge.instance
            .houses(oblast.dtekUrl!, chosen[0].id, chosen[1].id);
        return filterHouses([
          for (final e in data.entries)
            AddressOption(e.key, e.key == '-' ? 'Усі будинки' : e.key, {
              'queue': ((e.value['sub_type_reason'] as List?) ?? const [])
                  .map((x) => '$x')
                  .firstOrNull,
            }),
        ], q);
    }
  }

  @override
  Future<String?> queue(List<AddressOption> c) async =>
      AddressSource.queueOf(c.last);
}
