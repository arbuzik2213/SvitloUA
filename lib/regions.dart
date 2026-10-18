import 'i18n.dart';

/// Звідки беремо графік і чергу за адресою.
enum RegionKind {
  /// API Yasno (Київ, Дніпропетровщина).
  yasno,

  /// Сайти DTEK через невидимий браузер.
  dtek,

  /// Власні сервіси обленерго, розібрані в `sources/regional.dart`.
  native,

  /// Лише офіційна сторінка обленерго.
  web,
}

class Oblast {
  final String id;
  final String name;
  final String company;
  final RegionKind kind;

  /// Офіційна сторінка з графіком.
  final String webUrl;

  /// Yasno: регіон і оператори мереж (у Дніпропетровській їх два — DTEK і ЦЕК).
  final int? yasnoRegion;
  final List<int> yasnoDsos;
  final bool hasCities;

  /// Сторінка DTEK з `DisconSchedule`.
  final String? dtekUrl;

  /// Дзеркало даних DTEK, коли сайт недоступний.
  final String? mirrorUrl;

  /// Native: є пошук черги за адресою.
  final bool addressSearch;

  /// Native: є графік по чергах, який застосунок уміє розібрати.
  final bool schedule;

  /// Де офіційно дізнатися чергу, якщо пошуку за адресою немає
  /// (сторінка або PDF зі списком адрес).
  final String? queueHelpUrl;

  /// Пояснення для користувача про особливості області.
  final String? note;

  const Oblast({
    required this.id,
    required this.name,
    required this.company,
    required this.kind,
    required this.webUrl,
    this.yasnoRegion,
    this.yasnoDsos = const [],
    this.hasCities = true,
    this.dtekUrl,
    this.mirrorUrl,
    this.addressSearch = true,
    this.schedule = true,
    this.queueHelpUrl,
    this.note,
  });

  /// «Вінницька область» / «Vinnytsia Oblast».
  String get title => tr(id == 'kyiv' ? name : '$name область');

  /// Користувач обирає адресу (і черга визначається сама).
  bool get findsByAddress =>
      kind == RegionKind.yasno ||
      kind == RegionKind.dtek ||
      (kind == RegionKind.native && addressSearch);

  /// Користувач обирає чергу вручну (адреса не шукається).
  bool get manualQueue => kind == RegionKind.native && !addressSearch;

  /// Застосунок показує графік сам (а не сторінку обленерго).
  bool get nativeSchedule =>
      kind != RegionKind.web && (kind != RegionKind.native || schedule);

  /// Потрібно щось обрати (адресу чи чергу), перш ніж показати графік.
  bool get needsAddress => findsByAddress || manualQueue;

  /// Графік прив'язаний до адреси (без неї його не отримати) — тут
  /// черги самої по собі мало: Тернопіль, Волинь, Хмельниччина.
  bool get requiresAddress =>
      const {'ternopil', 'volyn', 'khmelnytskyi', 'vinnytsia'}.contains(id);

  /// Черги для простого вибору номера.
  List<String> get queueList {
    // У Києві 60 черг: 1.1 … 60.1 (підчерг .2 немає).
    if (id == 'kyiv') return [for (var i = 1; i <= 60; i++) 'GPV$i.1'];
    if (id == 'chernivtsi') return [for (var i = 1; i <= 12; i++) 'GPV$i'];
    return const [
      'GPV1.1',
      'GPV1.2',
      'GPV2.1',
      'GPV2.2',
      'GPV3.1',
      'GPV3.2',
      'GPV4.1',
      'GPV4.2',
      'GPV5.1',
      'GPV5.2',
      'GPV6.1',
      'GPV6.2',
    ];
  }
}

const _mirror =
    'https://raw.githubusercontent.com/Baskerville42/outage-data-ua/main/data';

/// Усі області, крім тимчасово окупованих. Київ першим, далі за алфавітом.
const oblasts = <Oblast>[
  Oblast(
    id: 'kyiv',
    name: 'Київ',
    company: 'ДТЕК Київські електромережі',
    kind: RegionKind.yasno,
    yasnoRegion: 25,
    yasnoDsos: [902],
    hasCities: false,
    mirrorUrl: '$_mirror/kyiv.json',
    webUrl: 'https://www.dtek-kem.com.ua/ua/shutdowns',
  ),
  Oblast(
    id: 'vinnytsia',
    name: 'Вінницька',
    company: 'Вінницяобленерго',
    kind: RegionKind.native,
    webUrl: 'https://disconnection.voe.com.ua/',
  ),
  Oblast(
    id: 'volyn',
    name: 'Волинська',
    company: 'Волиньобленерго',
    kind: RegionKind.native,
    webUrl:
        'https://energy.volyn.ua/spozhyvacham/perervy-u-elektropostachanni/hrafik-vidkliuchen/',
  ),
  Oblast(
    id: 'dnipro',
    name: 'Дніпропетровська',
    company: 'ДТЕК Дніпровські електромережі / ЦЕК',
    kind: RegionKind.yasno,
    yasnoRegion: 3,
    yasnoDsos: [301, 303],
    mirrorUrl: '$_mirror/dnipro.json',
    webUrl: 'https://www.dtek-dnem.com.ua/ua/shutdowns',
  ),
  Oblast(
    id: 'donetsk',
    name: 'Донецька',
    company: 'ДТЕК Донецькі електромережі',
    kind: RegionKind.dtek,
    dtekUrl: 'https://www.dtek-dem.com.ua/ua/shutdowns',
    webUrl: 'https://www.dtek-dem.com.ua/ua/shutdowns',
  ),
  Oblast(
    id: 'zhytomyr',
    name: 'Житомирська',
    company: 'Житомиробленерго',
    kind: RegionKind.native,
    webUrl: 'https://www.ztoe.com.ua/unhooking-search.php',
  ),
  Oblast(
    id: 'zakarpattia',
    name: 'Закарпатська',
    company: 'Закарпаттяобленерго',
    kind: RegionKind.native,
    addressSearch: false,
    webUrl:
        'https://zakarpat.energy/customers/break-in-electricity-supply/updated-information/',
    queueHelpUrl:
        'https://zakarpat.energy/customers/break-in-electricity-supply/schedule/',
  ),
  Oblast(
    id: 'zaporizhzhia',
    name: 'Запорізька',
    company: 'Запоріжжяобленерго',
    kind: RegionKind.native,
    addressSearch: false,
    webUrl: 'https://www.zoe.com.ua/outage/',
    queueHelpUrl:
        'https://script.google.com/macros/s/AKfycbwFgBo9W8JL_7FqghJ1hDiE-Fyxzs4GZJAq2xhTseOiv5ZnkusMKj0_g9R0DJKko19r/exec',
  ),
  Oblast(
    id: 'ivano-frankivsk',
    name: 'Івано-Франківська',
    company: 'Прикарпаттяобленерго',
    kind: RegionKind.native,
    webUrl: 'https://svitlo.oe.if.ua',
    queueHelpUrl: 'https://svitlo.oe.if.ua',
    note:
        'Прикарпаттяобленерго визначає чергу за особовим рахунком, а не за адресою.',
  ),
  Oblast(
    id: 'kyiv-region',
    name: 'Київська',
    company: 'ДТЕК Київські регіональні електромережі',
    kind: RegionKind.dtek,
    dtekUrl: 'https://www.dtek-krem.com.ua/ua/shutdowns',
    mirrorUrl: '$_mirror/kyiv-region.json',
    webUrl: 'https://www.dtek-krem.com.ua/ua/shutdowns',
  ),
  Oblast(
    id: 'kirovohrad',
    name: 'Кіровоградська',
    company: 'Кіровоградобленерго',
    kind: RegionKind.native,
    webUrl: 'https://kiroe.com.ua/electricity-blackout',
  ),
  Oblast(
    id: 'lviv',
    name: 'Львівська',
    company: 'Львівобленерго',
    kind: RegionKind.native,
    webUrl: 'https://poweron.loe.lviv.ua',
  ),
  Oblast(
    id: 'mykolaiv',
    name: 'Миколаївська',
    company: 'Миколаївобленерго',
    kind: RegionKind.native,
    webUrl: 'https://off.energy.mk.ua',
  ),
  Oblast(
    id: 'odesa',
    name: 'Одеська',
    company: 'ДТЕК Одеські електромережі',
    kind: RegionKind.dtek,
    dtekUrl: 'https://www.dtek-oem.com.ua/ua/shutdowns',
    mirrorUrl: '$_mirror/odesa.json',
    webUrl: 'https://www.dtek-oem.com.ua/ua/shutdowns',
  ),
  Oblast(
    id: 'poltava',
    name: 'Полтавська',
    company: 'Полтаваобленерго',
    kind: RegionKind.native,
    addressSearch: false,
    webUrl: 'https://www.poe.pl.ua/',
    queueHelpUrl:
        'https://www.poe.pl.ua/wp-content/uploads/2026/10/HPV_26_27-sajt-8.10.2026.pdf',
  ),
  Oblast(
    id: 'rivne',
    name: 'Рівненська',
    company: 'Рівнеобленерго',
    kind: RegionKind.native,
    addressSearch: false,
    webUrl: 'https://www.roe.vsei.ua/disconnections',
    queueHelpUrl: 'https://www.roe.vsei.ua/disconnections',
  ),
  Oblast(
    id: 'sumy',
    name: 'Сумська',
    company: 'Сумиобленерго',
    kind: RegionKind.native,
    webUrl: 'https://www.soe.com.ua/consumers/shutdowns?tab=hourly-schedules',
    queueHelpUrl: 'https://www.soe.com.ua/consumers/shutdowns?tab=outage-queue',
  ),
  Oblast(
    id: 'ternopil',
    name: 'Тернопільська',
    company: 'Тернопільобленерго',
    kind: RegionKind.native,
    webUrl: 'https://poweron.toe.com.ua',
  ),
  Oblast(
    id: 'kharkiv',
    name: 'Харківська',
    company: 'Харківобленерго',
    kind: RegionKind.native,
    addressSearch: false,
    webUrl: 'https://oblenergo.kharkiv.ua/uk',
    queueHelpUrl:
        'https://oblenergo.kharkiv.ua/sites/default/files/pdf/%D0%90%D0%B4%D1%80%D0%B5%D1%81%D0%B8%20%D1%82%D0%B0%20%D1%87%D0%B5%D1%80%D0%B3%D0%B8%2026-27.pdf',
  ),
  Oblast(
    id: 'kherson',
    name: 'Херсонська',
    company: 'Херсонобленерго',
    kind: RegionKind.native,
    addressSearch: false,
    webUrl: 'https://ksoe.com.ua/company/news/',
    note: 'Херсонобленерго зараз не застосовує погодинні графіки. Застосунок '
        'стежить за їхніми новинами.',
  ),
  Oblast(
    id: 'khmelnytskyi',
    name: 'Хмельницька',
    company: 'Хмельницькобленерго',
    kind: RegionKind.native,
    schedule: false,
    webUrl: 'https://hoe.com.ua/shutdown/new',
    note: 'Хмельницькобленерго не публікує погодинний графік на сайті. '
        'Застосунок показує вашу чергу і поточні відключення за адресою.',
  ),
  Oblast(
    id: 'cherkasy',
    name: 'Черкаська',
    company: 'Черкасиобленерго',
    kind: RegionKind.native,
    webUrl: 'https://www.cherkasyoblenergo.com/vidkliuchennia?lang=uk',
  ),
  Oblast(
    id: 'chernivtsi',
    name: 'Чернівецька',
    company: 'Чернівціобленерго',
    kind: RegionKind.native,
    webUrl: 'https://oblenergo.cv.ua/shutdowns/',
  ),
  Oblast(
    id: 'chernihiv',
    name: 'Чернігівська',
    company: 'Чернігівобленерго',
    kind: RegionKind.native,
    addressSearch: false,
    webUrl: 'https://chernihivoblenergo.com.ua/blackouts',
    queueHelpUrl: 'https://chernihivoblenergo.com.ua/blackouts',
    note: 'Чернігівобленерго публікує графік картинкою — застосунок розпізнає '
        'її на телефоні. Чергу визначають за особовим рахунком на їхньому сайті.',
  ),
];

Oblast? oblastById(String? id) => oblasts.where((o) => o.id == id).firstOrNull;

/// Місто для швидкого вибору: «Чернігів» → Чернігівська область.
class City {
  final String name;
  final String latin;
  final String oblastId;

  /// Обласний центр (показуємо в списку одразу; решту — лише в пошуку).
  final bool center;
  const City(this.name, this.latin, this.oblastId, {this.center = false});

  Oblast get oblast => oblasts.firstWhere((o) => o.id == oblastId);

  /// Назва мовою застосунку (латиницею для іноземних мов).
  String get title => currentLang == AppLang.uk ? name : latin;
}

const cities = [
  City('Вінниця', 'Vinnytsia', 'vinnytsia', center: true),
  City('Луцьк', 'Lutsk', 'volyn', center: true),
  City('Дніпро', 'Dnipro', 'dnipro', center: true),
  City('Житомир', 'Zhytomyr', 'zhytomyr', center: true),
  City('Ужгород', 'Uzhhorod', 'zakarpattia', center: true),
  City('Запоріжжя', 'Zaporizhzhia', 'zaporizhzhia', center: true),
  City('Івано-Франківськ', 'Ivano-Frankivsk', 'ivano-frankivsk', center: true),
  City('Кропивницький', 'Kropyvnytskyi', 'kirovohrad', center: true),
  City('Львів', 'Lviv', 'lviv', center: true),
  City('Миколаїв', 'Mykolaiv', 'mykolaiv', center: true),
  City('Одеса', 'Odesa', 'odesa', center: true),
  City('Полтава', 'Poltava', 'poltava', center: true),
  City('Рівне', 'Rivne', 'rivne', center: true),
  City('Суми', 'Sumy', 'sumy', center: true),
  City('Тернопіль', 'Ternopil', 'ternopil', center: true),
  City('Харків', 'Kharkiv', 'kharkiv', center: true),
  City('Херсон', 'Kherson', 'kherson', center: true),
  City('Хмельницький', 'Khmelnytskyi', 'khmelnytskyi', center: true),
  City('Черкаси', 'Cherkasy', 'cherkasy', center: true),
  City('Чернівці', 'Chernivtsi', 'chernivtsi', center: true),
  City('Чернігів', 'Chernihiv', 'chernihiv', center: true),
  // Інші великі міста — знаходяться пошуком.
  City('Бровари', 'Brovary', 'kyiv-region'),
  City('Біла Церква', 'Bila Tserkva', 'kyiv-region'),
  City('Ірпінь', 'Irpin', 'kyiv-region'),
  City('Буча', 'Bucha', 'kyiv-region'),
  City('Бориспіль', 'Boryspil', 'kyiv-region'),
  City('Фастів', 'Fastiv', 'kyiv-region'),
  City('Обухів', 'Obukhiv', 'kyiv-region'),
  City('Вишгород', 'Vyshhorod', 'kyiv-region'),
  City('Кривий Ріг', 'Kryvyi Rih', 'dnipro'),
  City("Кам'янське", 'Kamianske', 'dnipro'),
  City('Нікополь', 'Nikopol', 'dnipro'),
  City('Павлоград', 'Pavlohrad', 'dnipro'),
  City('Новомосковськ', 'Novomoskovsk', 'dnipro'),
  City('Краматорськ', 'Kramatorsk', 'donetsk'),
  City("Слов'янськ", 'Sloviansk', 'donetsk'),
  City('Кременчук', 'Kremenchuk', 'poltava'),
  City('Лубни', 'Lubny', 'poltava'),
  City('Миргород', 'Myrhorod', 'poltava'),
  City('Ізмаїл', 'Izmail', 'odesa'),
  City('Чорноморськ', 'Chornomorsk', 'odesa'),
  City('Білгород-Дністровський', 'Bilhorod-Dnistrovskyi', 'odesa'),
  City('Мукачево', 'Mukachevo', 'zakarpattia'),
  City('Берегове', 'Berehove', 'zakarpattia'),
  City("Кам'янець-Подільський", 'Kamianets-Podilskyi', 'khmelnytskyi'),
  City('Шепетівка', 'Shepetivka', 'khmelnytskyi'),
  City('Умань', 'Uman', 'cherkasy'),
  City('Сміла', 'Smila', 'cherkasy'),
  City('Бердичів', 'Berdychiv', 'zhytomyr'),
  City('Коростень', 'Korosten', 'zhytomyr'),
  City('Новоград-Волинський', 'Zviahel', 'zhytomyr'),
  City('Коломия', 'Kolomyia', 'ivano-frankivsk'),
  City('Калуш', 'Kalush', 'ivano-frankivsk'),
  City('Дрогобич', 'Drohobych', 'lviv'),
  City('Стрий', 'Stryi', 'lviv'),
  City('Червоноград', 'Sheptytskyi', 'lviv'),
  City('Ковель', 'Kovel', 'volyn'),
  City('Володимир', 'Volodymyr', 'volyn'),
  City('Вараш', 'Varash', 'rivne'),
  City('Дубно', 'Dubno', 'rivne'),
  City('Шостка', 'Shostka', 'sumy'),
  City('Конотоп', 'Konotop', 'sumy'),
  City('Ніжин', 'Nizhyn', 'chernihiv'),
  City('Прилуки', 'Pryluky', 'chernihiv'),
  City('Олександрія', 'Oleksandriia', 'kirovohrad'),
  City('Лозова', 'Lozova', 'kharkiv'),
  City('Ізюм', 'Izium', 'kharkiv'),
  City('Первомайськ', 'Pervomaisk', 'mykolaiv'),
  City('Вознесенськ', 'Voznesensk', 'mykolaiv'),
  City('Жмеринка', 'Zhmerynka', 'vinnytsia'),
  City('Могилів-Подільський', 'Mohyliv-Podilskyi', 'vinnytsia'),
  City('Чортків', 'Chortkiv', 'ternopil'),
];
