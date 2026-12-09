import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models.dart';
import '../emergency.dart';
import '../places.dart';
import '../reminders.dart';
import '../refresh.dart';
import '../regions.dart';
import '../sources/common.dart';
import '../sources/schedule_service.dart';
import '../theme.dart';
import '../widgets/day_strip.dart';
import '../widgets/pressable.dart';
import 'address_screen.dart';
import 'place_screen.dart';
import 'settings_screen.dart';
import '../i18n.dart';

List<String> get _nameSuggestions => [tr('Дім'), tr('Робота'), tr('Батьки'), tr('Дача'), tr('Офіс')];

/// Запитує назву графіка («Дім», «Робота»…). null — скасовано.
Future<String?> askPlaceName(BuildContext context, {String? initial}) {
  final used = PlaceStore.instance.places.map((p) => p.name).toSet();
  final suggestion = initial ??
      _nameSuggestions.firstWhere((n) => !used.contains(n),
          orElse: () => tr('Графік {0}', [used.length + 1]));
  final controller = TextEditingController(text: suggestion)
    ..selection = TextSelection(baseOffset: 0, extentOffset: suggestion.length);
  return showCupertinoDialog<String>(
    context: context,
    builder: (c) => CupertinoAlertDialog(
      title: Text(initial == null ? tr('Як назвати графік?') : tr('Нова назва')),
      content: Padding(
        padding: const EdgeInsets.only(top: 12),
        child: CupertinoTextField(
          controller: controller,
          autofocus: true,
          placeholder: tr('Наприклад, Дім'),
          onSubmitted: (v) =>
              Navigator.pop(c, v.trim().isEmpty ? suggestion : v.trim()),
        ),
      ),
      actions: [
        CupertinoDialogAction(
            child: Text(tr('Скасувати')), onPressed: () => Navigator.pop(c)),
        CupertinoDialogAction(
          isDefaultAction: true,
          child: Text(tr('Зберегти')),
          onPressed: () {
            final v = controller.text.trim();
            Navigator.pop(c, v.isEmpty ? suggestion : v);
          },
        ),
      ],
    ),
  );
}

/// Головне меню: усі збережені графіки, додавання нового, налаштування.
class PlacesScreen extends StatefulWidget {
  const PlacesScreen({super.key, this.onOpen, this.selectedId});

  /// Дві панелі: графік відкривається праворуч, а не окремим екраном.
  final void Function(Place place)? onOpen;

  /// Обране місце (підсвічуємо картку в лівій панелі).
  final String? selectedId;

  @override
  State<PlacesScreen> createState() => _PlacesScreenState();
}

class _PlacesScreenState extends State<PlacesScreen>
    with WidgetsBindingObserver {
  final _store = PlaceStore.instance;

  /// Зміна ключа змушує картки перезавантажити графіки.
  int _generation = 0;
  int _now = _unixNow();
  Timer? _clock;

  /// Останні завантажені графіки карток — для нагадувань.
  final _loaded = <String, RegionSchedule>{};
  final _emergency = <String, String?>{};
  Timer? _remindDebounce;

  void _onLoaded(Place place, LoadResult r) {
    _loaded[place.id] = r.schedule;
    _emergency[place.id] = r.emergency;
    _scheduleReminders();
  }

  void _scheduleReminders() {
    _remindDebounce?.cancel();
    _remindDebounce = Timer(const Duration(seconds: 2), () {
      final items = [
        for (final p in _store.places)
          if (_loaded[p.id] != null) (p, _loaded[p.id]!),
      ];
      // Статистика, нагадування й віджет — з тих самих даних.
      afterSchedulesLoaded(items, emergencies: _emergency);
    });
  }

  static int _unixNow() => DateTime.now().millisecondsSinceEpoch ~/ 1000;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Увімкнули/вимкнули нагадування чи змінили час — переплануємо.
    Settings.instance.addListener(_scheduleReminders);
    _clock = Timer.periodic(
        const Duration(seconds: 30), (_) => setState(() => _now = _unixNow()));
    _askNotificationsOnce();
  }

  /// Один раз питаємо дозвіл на сповіщення: про екстрені відключення
  /// повідомляємо й без увімкнених нагадувань.
  Future<void> _askNotificationsOnce() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool('asked_notifications') == true) return;
    if (!Settings.instance.emergencyAlerts || _store.places.isEmpty) return;
    await prefs.setBool('asked_notifications', true);
    await Reminders.instance.requestPermission();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    Settings.instance.removeListener(_scheduleReminders);
    _remindDebounce?.cancel();
    _clock?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    setState(() {
      _generation++;
      _now = _unixNow();
    });
  }

  Future<void> _add() async {
    final r = await pickAddress(context);
    if (r == null || !mounted) return;
    final name = await askPlaceName(context);
    if (name == null) return;
    await _store.add(name: name, oblastId: r.oblast.id, address: r.address);
  }

  Future<void> _open(Place p) async {
    if (widget.onOpen != null) {
      widget.onOpen!(p);
      return;
    }
    await Navigator.push(
        context, MaterialPageRoute(builder: (_) => PlaceScreen(placeId: p.id)));
    _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ListenableBuilder(
      listenable: _store,
      builder: (context, _) {
        final places = _store.places;
        return Scaffold(
          body: CustomScrollView(
            physics: const BouncingScrollPhysics(
                parent: AlwaysScrollableScrollPhysics()),
            slivers: [
              SliverSafeArea(
                bottom: false,
                sliver: SliverToBoxAdapter(child: _header(p)),
              ),
              if (places.isNotEmpty)
                CupertinoSliverRefreshControl(onRefresh: _refresh),
              if (!_store.loaded)
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.only(top: 120),
                    child: Center(child: CupertinoActivityIndicator()),
                  ),
                )
              else if (places.isEmpty)
                SliverToBoxAdapter(child: _empty(p))
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                  sliver: SliverList.separated(
                    itemCount: places.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (_, i) => _PlaceCard(
                      key: ValueKey(
                          '${places[i].id}-$_generation-${places[i].address?.queue}'),
                      place: places[i],
                      now: _now,
                      selected: places[i].id == widget.selectedId,
                      onTap: () => _open(places[i]),
                      onLoaded: (r) => _onLoaded(places[i], r),
                    ),
                  ),
                ),
              if (places.isNotEmpty)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 48),
                  sliver: SliverToBoxAdapter(child: _AddButton(onTap: _add)),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _header(Palette p) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 12, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(kyivDate(_now).toUpperCase(), style: label(p.muted)),
                const SizedBox(height: 6),
                Text(tr('Є Світло'), style: display(34, color: p.ink)),
              ],
            ),
          ),
          Pressable(
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SettingsScreen()),
            ),
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Icon(CupertinoIcons.gear, color: p.ink, size: 26),
            ),
          ),
        ],
      ),
    );
  }

  Widget _empty(Palette p) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 80, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tr('Коли вимкнуть\nсвітло'), style: display(30, color: p.ink)),
          const SizedBox(height: 12),
          Text(
            tr('Додайте графік для дому, роботи чи батьків — застосунок сам бере його з сайту обленерго.'),
            style: body(16, color: p.muted),
          ),
          const SizedBox(height: 24),
          _AddButton(onTap: _add, filled: true),
        ],
      ),
    );
  }
}

class _AddButton extends StatelessWidget {
  const _AddButton({required this.onTap, this.filled = false});
  final VoidCallback onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Pressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          color: filled ? p.ink : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: filled ? p.ink : p.line, width: 1.2),
        ),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(CupertinoIcons.add, size: 18, color: filled ? p.paper : p.ink),
          const SizedBox(width: 8),
          Text(tr('Додати графік'),
              style: body(16,
                  weight: FontWeight.w600, color: filled ? p.paper : p.ink)),
        ]),
      ),
    );
  }
}

/// Картка графіка: назва, адреса, чи є світло зараз і смуга дня.
class _PlaceCard extends StatefulWidget {
  const _PlaceCard({
    super.key,
    required this.place,
    required this.now,
    required this.onTap,
    required this.onLoaded,
    this.selected = false,
  });
  final Place place;
  final bool selected;
  final int now;
  final VoidCallback onTap;
  final ValueChanged<LoadResult> onLoaded;

  @override
  State<_PlaceCard> createState() => _PlaceCardState();
}

class _PlaceCardState extends State<_PlaceCard> {
  LoadResult? _result;
  String? _error;

  Oblast? get _oblast => widget.place.oblast;

  String? get _emergency =>
      EmergencyDismissals.instance.visible(widget.place.id, _result?.emergency);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final o = _oblast;
    final a = widget.place.address;
    if (o == null || a == null || !o.nativeSchedule) return;
    try {
      final r = await ScheduleService().load(o, a);
      // Черга будинку змінилася — зберігаємо нову (картка перебудується).
      final fresh = r.updatedAddress(a);
      if (fresh != null) {
        await PlaceStore.instance.update(widget.place.copyWith(address: fresh));
      }
      if (mounted) setState(() => _result = r);
      widget.onLoaded(r);
    } catch (e) {
      if (mounted) setState(() => _error = tr('не вдалося завантажити'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final o = _oblast;
    final a = widget.place.address;
    final where = [
      if (a != null && a.hasAddress) a.line,
      if (o != null) o.title,
    ].join(' · ');

    final (title, subtitle, color, day) = _status(p);

    return Pressable(
      onTap: widget.onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
              color: widget.selected ? p.ink : p.line,
              width: widget.selected ? 1.5 : 1),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(
                child: Text(widget.place.name.toUpperCase(),
                    overflow: TextOverflow.ellipsis, style: label(p.muted)),
              ),
              if (a != null && a.queue.isNotEmpty && o?.nativeSchedule == true)
                Text(tr('черга {0}', [queueShort(a.queue)]),
                    style: body(13, color: p.muted)),
            ]),
            const SizedBox(height: 10),
            Row(children: [
              Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(title,
                    overflow: TextOverflow.ellipsis,
                    style: display(21, color: p.ink)),
              ),
            ]),
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsets.only(left: 22),
              child: Text(subtitle, style: body(14.5, color: p.ink)),
            ),
            if (_emergency != null) ...[
              const SizedBox(height: 12),
              Row(children: [
                const Icon(CupertinoIcons.exclamationmark_triangle_fill, size: 14, color: Color(0xFFD9442E)),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(tr('екстрені відключення в регіоні'),
                      style: body(13, weight: FontWeight.w600, color: const Color(0xFFD9442E))),
                ),
              ]),
            ] else if (day != null) ...[
              const SizedBox(height: 14),
              DayStrip(day: day, now: widget.now, height: 10, showHours: false),
            ],
            const SizedBox(height: 12),
            Text(where,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: body(13, color: p.muted)),
          ],
        ),
      ),
    );
  }

  /// (заголовок, підзаголовок, колір крапки, графік сьогодні)
  (String, String, Color, DaySchedule?) _status(Palette p) {
    final o = _oblast;
    final a = widget.place.address;
    if (o == null) return (tr('Область не знайдено'), '', p.muted, null);
    if (!o.nativeSchedule || a == null) {
      return (tr('Графік на сайті'), o.company, p.muted, null);
    }
    if (_error != null) return (tr('Немає даних'), _error!, p.muted, null);
    final r = _result;
    if (r == null) return (tr('Завантаження…'), ' ', p.line, null);

    final s = r.schedule;
    final em = EmergencyDismissals.instance.visible(widget.place.id, r.emergency);
    if (em != null && s.days.isEmpty) {
      return (tr('Графік не діє'), tr('екстрені відключення в регіоні'), const Color(0xFFD9442E), null);
    }
    if (!o.schedule) {
      return r.notice == null
          ? (tr('Відключень немає'), tr('за адресою зараз'), p.light, null)
          : (tr('Є відключення'), r.notice!.split('\n').first, p.dark, null);
    }
    final today =
        s.days[kyivToday(widget.now)]?[a.queue];
    if (s.days.isEmpty && r.news.isNotEmpty) {
      return (
        tr('ГПВ не опубліковано'),
        tr('є свіжі повідомлення обленерго'),
        p.muted,
        null
      );
    }
    if (s.days.isEmpty || !s.queueNames.containsKey(a.queue)) {
      return (tr('Графіків немає'), tr('найімовірніше, відключень не буде'), p.light, today);
    }
    final st = QueueStatus.compute(s.intervalsFor(a.queue), widget.now);
    final cur = st.current;
    if (cur == null) {
      return (tr('Невідомо'), tr('графік на зараз не опубліковано'), p.muted, today);
    }
    final left = formatDuration(cur.end - widget.now);
    return switch (cur.power) {
      Power.on => (
          tr('Світло є'),
          st.nextOff == null
              ? tr('відключень далі не заплановано')
              : tr('вимкнуть о {0}', [kyivTime(st.nextOff!.start)]),
          p.light,
          today
        ),
      Power.off => (
          tr('Світла немає'),
          tr('увімкнуть о {0} · ще {1}', [kyivTime(cur.end), left]),
          p.dark,
          today
        ),
      Power.maybe => (
          tr('Можливо вимкнуть'),
          tr('до {0}', [kyivTime(cur.end)]),
          p.maybe,
          today
        ),
    };
  }
}
