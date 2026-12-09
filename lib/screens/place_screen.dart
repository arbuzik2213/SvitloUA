import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../address.dart';
import '../models.dart';
import '../emergency.dart';
import '../places.dart';
import '../stats.dart';
import '../share_export.dart';
import '../regions.dart';
import '../sources/common.dart';
import '../sources/schedule_service.dart';
import '../theme.dart';
import '../widgets/day_strip.dart';
import '../widgets/dial.dart';
import '../widgets/pressable.dart';
import 'address_screen.dart';
import 'all_queues_screen.dart';
import 'stats_screen.dart';
import 'places_screen.dart' show askPlaceName;
import 'article_screen.dart';
import '../sources/news.dart';
import '../i18n.dart';

/// Графік одного збереженого місця.
class PlaceScreen extends StatefulWidget {
  const PlaceScreen({super.key, required this.placeId, this.embedded = false});
  final String placeId;

  /// Права панель головного екрана (розкритий iPhone Duo, iPad): без кнопки
  /// «назад», після видалення нікуди не переходимо.
  final bool embedded;

  @override
  State<PlaceScreen> createState() => _PlaceScreenState();
}

class _PlaceScreenState extends State<PlaceScreen> with WidgetsBindingObserver {
  final _service = ScheduleService();

  Place? _place;
  Oblast? _oblast;
  SavedAddress? _address;
  bool _restored = false;
  LoadResult? _result;
  String? _error;
  bool _loading = false;
  int _now = _unixNow();
  Timer? _clock;
  Timer? _autoRefresh;

  static int _unixNow() => DateTime.now().millisecondsSinceEpoch ~/ 1000;

  String? get _queue => _address?.queue;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _restore();
    _clock = Timer.periodic(
      const Duration(seconds: 30),
      (_) => setState(() => _now = _unixNow()),
    );
    _autoRefresh = Timer.periodic(const Duration(minutes: 15), (_) => _load());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _clock?.cancel();
    _autoRefresh?.cancel();
    super.dispose();
  }

  /// Повернулися в застосунок — одразу оновлюємо час і графік.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      setState(() => _now = _unixNow());
      _load();
    }
  }

  Future<void> _restore() async {
    final place = PlaceStore.instance.byId(widget.placeId);
    setState(() {
      _place = place;
      _oblast = place?.oblast;
      _address = place?.address;
      _restored = true;
    });
    await _load();
  }

  Future<void> _load() async {
    final oblast = _oblast;
    if (oblast == null ||
        _address == null ||
        !oblast.nativeSchedule ||
        _loading) {
      return;
    }
    final address = _address;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await _service.load(oblast, address);
      if (!mounted || address != _address) return;
      // Черга будинку змінилася (обленерго перенумерувало черги) —
      // запамʼятовуємо нову, щоб графік збігався з Yasno / Київ Цифровий.
      final fresh = result.updatedAddress(address);
      if (fresh != null && _place != null) {
        final updated = _place!.copyWith(address: fresh);
        await PlaceStore.instance.update(updated);
        if (!mounted) return;
        _place = updated;
        _address = fresh;
      }
      setState(() {
        _result = result;
        if (_place != null) StatsStore.instance.record(_place!, result.schedule);
        _now = _unixNow();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = '$e'.replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _changeAddress() async {
    final r = await pickAddress(context);
    if (r == null || _place == null) return;
    final updated = _place!.copyWith(
        oblastId: r.oblast.id,
        address: r.address,
        clearAddress: r.address == null);
    await PlaceStore.instance.update(updated);
    setState(() {
      _place = updated;
      _oblast = r.oblast;
      _address = r.address;
      _result = null;
      _error = null;
    });
    await _load();
  }

  Future<void> _openAllQueues() async {
    await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) => AllQueuesScreen(
          schedule: _result!.schedule,
          regionName: _oblast!.title,
          now: _now,
          selected: _queue,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final oblast = _oblast;

    return Scaffold(
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        ),
        slivers: [
          SliverSafeArea(
            bottom: false,
            sliver: SliverToBoxAdapter(
              child: Column(children: [_topBar(p), _header(p, oblast)]),
            ),
          ),
          if (_address != null) CupertinoSliverRefreshControl(onRefresh: _load),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 48),
            sliver: SliverList.list(children: _content(p, oblast)),
          ),
        ],
      ),
    );
  }

  Future<void> _rename() async {
    final name = await askPlaceName(context, initial: _place?.name);
    if (name == null || _place == null) return;
    final updated = _place!.copyWith(name: name);
    await PlaceStore.instance.update(updated);
    setState(() => _place = updated);
  }

  Future<void> _delete() async {
    final ok = await showCupertinoDialog<bool>(
      context: context,
      builder: (c) => CupertinoAlertDialog(
        title: Text(tr('Видалити «{0}»?', [_place?.name])),
        content:
            Text(tr('Графік зникне зі списку. Додати його можна знову.')),
        actions: [
          CupertinoDialogAction(
              child: Text(tr('Скасувати')),
              onPressed: () => Navigator.pop(c, false)),
          CupertinoDialogAction(
              isDestructiveAction: true,
              child: Text(tr('Видалити')),
              onPressed: () => Navigator.pop(c, true)),
        ],
      ),
    );
    if (ok != true || _place == null) return;
    await StatsStore.instance.forget(_place!.id);
    await PlaceStore.instance.remove(_place!.id);
    if (mounted && !widget.embedded) Navigator.pop(context);
  }

  Future<void> _addToCalendar() async {
    final place = _place, schedule = _result?.schedule;
    if (place == null || schedule == null) return;
    if (icsEventCount(buildIcs(place, schedule)) == 0) {
      await showCupertinoDialog<void>(
        context: context,
        builder: (c) => CupertinoAlertDialog(
          title: Text(tr('Відключень немає')),
          content: Text(tr('У найближчому графіку немає відключень — додавати в календар нічого.')),
          actions: [
            CupertinoDialogAction(child: const Text('OK'), onPressed: () => Navigator.pop(c)),
          ],
        ),
      );
      return;
    }
    if (mounted) await shareCalendar(context, place, schedule);
  }

  void _menu() {
    showCupertinoModalPopup<void>(
      context: context,
      builder: (c) => CupertinoActionSheet(
        title: Text(_place?.name ?? ''),
        actions: [
          if (_result?.schedule != null && _place != null) ...[
            CupertinoActionSheetAction(
                onPressed: () {
                  Navigator.pop(c);
                  shareScheduleText(context, _place!, _result!.schedule);
                },
                child: Text(tr('Поділитися графіком'))),
            CupertinoActionSheetAction(
                onPressed: () {
                  Navigator.pop(c);
                  _addToCalendar();
                },
                child: Text(tr('Додати в календар'))),
            CupertinoActionSheetAction(
                onPressed: () {
                  Navigator.pop(c);
                  Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => StatsScreen(place: _place!)));
                },
                child: Text(tr('Статистика'))),
          ],
          CupertinoActionSheetAction(
              onPressed: () {
                Navigator.pop(c);
                _rename();
              },
              child: Text(tr('Перейменувати'))),
          CupertinoActionSheetAction(
              onPressed: () {
                Navigator.pop(c);
                _changeAddress();
              },
              child: Text(tr('Змінити адресу чи чергу'))),
          CupertinoActionSheetAction(
              isDestructiveAction: true,
              onPressed: () {
                Navigator.pop(c);
                _delete();
              },
              child: Text(tr('Видалити'))),
        ],
        cancelButton: CupertinoActionSheetAction(
            onPressed: () => Navigator.pop(c), child: Text(tr('Скасувати'))),
      ),
    );
  }

  Widget _topBar(Palette p) => Padding(
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
        child: Row(children: [
          if (widget.embedded)
            const SizedBox(height: 40)
          else
          Pressable(
            onTap: () => Navigator.maybePop(context),
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(CupertinoIcons.back, color: p.ink, size: 22),
                const SizedBox(width: 2),
                Text(tr('Графіки'), style: body(16, color: p.ink)),
              ]),
            ),
          ),
          const Spacer(),
          Pressable(
            onTap: _menu,
            child: Padding(
              padding: const EdgeInsets.all(8),
              child:
                  Icon(CupertinoIcons.ellipsis_circle, color: p.ink, size: 24),
            ),
          ),
        ]),
      );

  Widget _header(Palette p, Oblast? oblast) {
    final a = _address;
    final hasLine = a != null && a.hasAddress;
    final title = hasLine ? a.line : (oblast?.title ?? tr('Оберіть'));
    final sub = !hasLine
        ? null
        : [if (a.place.isNotEmpty) a.place, if (oblast != null) oblast.title]
            .join(' · ');

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Pressable(
              onTap: _changeAddress,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                      (_place?.name ?? (hasLine ? tr('Адреса') : tr('Область')))
                          .toUpperCase(),
                      style: label(p.muted)),
                  const SizedBox(height: 4),
                  Row(children: [
                    Flexible(
                      child: Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style:
                            display(19, weight: FontWeight.w500, color: p.ink),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(CupertinoIcons.chevron_down, size: 15, color: p.muted),
                  ]),
                  if (sub != null && sub.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(sub,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: body(13, color: p.muted)),
                  ],
                ],
              ),
            ),
          ),
          if (_queue != null) ...[
            const SizedBox(width: 12),
            Container(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 9),
              decoration: BoxDecoration(
                color: p.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: p.line),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(tr('ЧЕРГА'), style: label(p.muted).copyWith(fontSize: 10)),
                  const SizedBox(height: 2),
                  Text(queueShort(_queue!),
                      style:
                          display(18, weight: FontWeight.w600, color: p.ink)),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _content(Palette p, Oblast? oblast) {
    if (oblast == null) {
      if (!_restored) return const [];
      return [
        const SizedBox(height: 120),
        Text(tr('Коли вимкнуть світло'), style: display(28, color: p.ink)),
        const SizedBox(height: 12),
        Text(
          tr('Введіть адресу — і побачите графік відключень саме для вашого будинку.'),
          style: body(16, color: p.muted),
        ),
        const SizedBox(height: 24),
        _TextButton(text: tr('Ввести адресу'), onTap: _changeAddress, filled: true),
      ];
    }

    if (_address == null) {
      return [
        const SizedBox(height: 120),
        Text(tr('Вкажіть адресу'), style: display(28, color: p.ink)),
        const SizedBox(height: 24),
        _TextButton(text: tr('Ввести адресу'), onTap: _changeAddress, filled: true),
      ];
    }

    final result = _result;
    if (result == null) {
      if (_loading || _error == null) {
        return [
          const SizedBox(height: 160),
          const Center(child: CupertinoActivityIndicator(radius: 14)),
          if (oblast.kind == RegionKind.dtek) ...[
            const SizedBox(height: 14),
            Center(
              child: Text(tr('Завантажуємо графік з сайту DTEK…'),
                  style: body(14, color: p.muted)),
            ),
          ],
        ];
      }
      return [
        const SizedBox(height: 80),
        Text(tr('Не вийшло\nзавантажити'), style: display(26, color: p.ink)),
        const SizedBox(height: 12),
        Text(_error!, style: body(14, color: p.muted)),
        const SizedBox(height: 24),
        _TextButton(text: tr('Ще раз'), onTap: _load, filled: true),
      ];
    }

    final schedule = result.schedule;
    final queue = _queue;
    final widgets = <Widget>[];

    if (result.fromCache) {
      widgets.add(Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text(
          tr('Немає зʼєднання — показано збережений графік.'),
          style: body(13.5, color: p.muted),
        ),
      ));
    }

    final emergency = _place == null
        ? result.emergency
        : EmergencyDismissals.instance.visible(_place!.id, result.emergency);
    if (emergency != null) {
      widgets.add(const SizedBox(height: 16));
      widgets.add(EmergencyCard(
        text: emergency,
        onDismiss: _place == null
            ? null
            : () async {
                await EmergencyDismissals.instance.dismiss(_place!.id, emergency);
                if (mounted) setState(() {});
              },
      ));
    }

    if (result.notice != null && result.notice != result.emergency) {
      widgets.add(const SizedBox(height: 16));
      widgets.add(_NoticeCard(text: result.notice!));
    }

    if (!oblast.nativeSchedule) {
      widgets.addAll(_noScheduleSource(p, oblast, result));
    } else if (schedule.days.isEmpty && result.news.isNotEmpty) {
      widgets.addAll(_unpublished(p, oblast));
    } else if (schedule.days.isEmpty && emergency != null) {
      // Графік скасовано — не пишемо «відключень не заплановано».
    } else if (schedule.days.isEmpty) {
      widgets.addAll(_noOutages(p, schedule));
    } else if (queue == null || !schedule.queueNames.containsKey(queue)) {
      widgets.addAll(_queueMissing(p));
    } else {
      widgets.addAll(_queueView(p, schedule, queue));
    }

    if (result.news.isNotEmpty) widgets.addAll(_newsSection(p, result.news));

    widgets.add(const SizedBox(height: 40));
    widgets.add(Text(
      [
        tr('Дані: {0}', [schedule.source]),
        if (schedule.updated.isNotEmpty) tr('Оновлено {0}', [schedule.updated]),
      ].join('\n'),
      style: body(12, color: p.muted, height: 1.5),
    ));
    return widgets;
  }

  /// Обленерго ще не опублікувало графік (Вінниця, Кіровоград, Херсон).
  List<Widget> _unpublished(Palette p, Oblast oblast) => [
        const SizedBox(height: 28),
        Text(tr('Графік ГПВ\nне опубліковано'), style: display(26, color: p.ink)),
        const SizedBox(height: 12),
        Text(
          tr('{0} зараз не публікує погодинний графік. Щойно він зʼявиться в їхніх повідомленнях — застосунок покаже його тут.', [oblast.company]),
          style: body(15, color: p.muted),
        ),
      ];

  /// Останні повідомлення обленерго — читаються прямо в застосунку.
  List<Widget> _newsSection(Palette p, List<NewsItem> news) => [
        const SizedBox(height: 36),
        Text(tr('ПОВІДОМЛЕННЯ ОБЛЕНЕРГО'), style: label(p.muted)),
        const SizedBox(height: 6),
        for (final n in news.take(8))
          Pressable(
            onTap: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => ArticleScreen(item: n))),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: p.line))),
              child: Row(children: [
                Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (n.date != null)
                          Text(kyivDateWithYear(n.date!),
                              style: body(12.5, color: p.muted)),
                        const SizedBox(height: 2),
                        Text(n.title,
                            style: body(15.5,
                                weight: FontWeight.w500, color: p.ink)),
                      ]),
                ),
                Icon(CupertinoIcons.chevron_right, size: 15, color: p.muted),
              ]),
            ),
          ),
      ];

  /// Хмельниччина: графіка немає, є черга й поточні відключення за адресою.
  List<Widget> _noScheduleSource(Palette p, Oblast oblast, LoadResult r) {
    return [
      const SizedBox(height: 28),
      Text(
        r.notice == null
            ? tr('Зараз відключень\nза адресою немає')
            : tr('Є відключення'),
        style: display(26, color: p.ink),
      ),
      const SizedBox(height: 12),
      if (oblast.note != null)
        Text(tr(oblast.note!), style: body(15, color: p.muted)),
    ];
  }

  List<Widget> _noOutages(Palette p, RegionSchedule schedule) {
    return [
      const SizedBox(height: 28),
      Center(
        child: DayDial(
          size: _dialSize,
          intervals: [PowerInterval(_now - 86400, _now + 2 * 86400, Power.on)],
          now: _now,
          child: _dialCenter(p, tr('Графіків немає'), tr('найімовірніше,\nвідключень не буде'), null),
        ),
      ),
      const SizedBox(height: 28),
      Text(
        tr('Обленерго зараз не публікує графік для вашої адреси — отже, планових відключень, найімовірніше, не буде. Щойно графік зʼявиться, застосунок покаже його й нагадає.'),
        style: body(15, color: p.muted, height: 1.45),
      ),
    ];
  }

  List<Widget> _queueMissing(Palette p) {
    return [
      const SizedBox(height: 64),
      Text(tr('Черги {0}\nнемає в графіку', [queueShort(_queue ?? '')]),
          style: display(26, color: p.ink)),
      const SizedBox(height: 12),
      Text(
        tr('Графік опубліковано, але вашої черги в ньому немає — найімовірніше, відключень для неї не заплановано.'),
        style: body(15.5, color: p.muted),
      ),
      const SizedBox(height: 24),
      _TextButton(text: tr('Усі черги'), onTap: _openAllQueues),
    ];
  }

  List<Widget> _queueView(Palette p, RegionSchedule schedule, String queue) {
    final intervals = schedule.intervalsFor(queue);
    final status = QueueStatus.compute(intervals, _now);
    final current = status.current;


    String title;
    String subtitle;
    String? left;
    if (current == null) {
      title = tr('Невідомо');
      subtitle = tr('графік на зараз\nще не опубліковано');
    } else {
      final ends = current.end;
      final endsText = _isLastSlot(intervals, current)
          ? tr('до кінця графіка')
          : tr('до {0}', [kyivTime(ends)]);
      switch (current.power) {
        case Power.on:
          title = tr('Світло є');
        case Power.off:
          title = tr('Світла немає');
        case Power.maybe:
          title = tr('Можливо');
      }
      // Відключення до кінця опублікованого графіка — коли увімкнуть, невідомо.
      subtitle = current.power == Power.off && !_isLastSlot(intervals, current)
          ? tr('увімкнуть о {0}', [kyivTime(ends)])
          : endsText;
      left = tr('ще {0}', [formatDuration(ends - _now)]);
    }

    final widgets = <Widget>[
      const SizedBox(height: 28),
      Center(
        child: DayDial(
          size: _dialSize,
          intervals: intervals,
          now: _now,
          child: _dialCenter(p, title, subtitle, left),
        ),
      ),
      const SizedBox(height: 14),
      DialLegend(maybe: intervals.any((i) => i.power == Power.maybe)),
      const SizedBox(height: 28),
    ];

    final next = status.nextOff;
    if (current?.power != Power.off) {
      widgets.add(_NextCard(
        title: tr('НАСТУПНЕ ВІДКЛЮЧЕННЯ'),
        value: next == null
            ? tr('Не заплановано')
            : '${kyivTime(next.start)} – ${kyivTime(next.end)}',
        note: next == null
            ? tr('в опублікованому графіку')
            : tr('{0} · {1} · через {2}', [_dayWord(schedule, next.start), formatDuration(next.duration), formatDuration(next.start - _now)]),
      ));
    }

    for (final day in schedule.sortedDays) {
      final sch = schedule.days[day]![queue];
      if (sch == null || day + 86400 <= _now) continue;
      if (!Settings.instance.showTomorrow && day > kyivToday(_now)) continue;
      widgets.addAll(_daySection(p, schedule, day, sch, intervals));
    }

    widgets.add(const SizedBox(height: 20));
    widgets.add(Pressable(
      onTap: _openAllQueues,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          border: Border.symmetric(horizontal: BorderSide(color: p.line)),
        ),
        child: Row(children: [
          Text(tr('Графік усіх черг'),
              style: body(16, weight: FontWeight.w500, color: p.ink)),
          const Spacer(),
          Icon(CupertinoIcons.chevron_right, size: 16, color: p.muted),
        ]),
      ),
    ));
    return widgets;
  }

  /// На iPad циферблат більший.
  double get _dialSize =>
      MediaQuery.sizeOf(context).shortestSide >= 600 ? 340 : 280;

  bool _isLastSlot(List<PowerInterval> intervals, PowerInterval iv) =>
      identical(intervals.last, iv);

  String _dayWord(RegionSchedule schedule, int t) {
    final dayStart =
        schedule.sortedDays.lastWhere((d) => d <= t, orElse: () => t);
    if (dayStart == kyivToday(_now)) return tr('сьогодні');
    if (dayStart > kyivToday(_now)) return tr('завтра');
    return kyivShortDate(t);
  }

  Widget _dialCenter(Palette p, String title, String subtitle, String? left) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(title, style: display(24, color: p.ink)),
        ),
        const SizedBox(height: 8),
        Text(
          subtitle,
          textAlign: TextAlign.center,
          style: body(14.5, color: p.ink, height: 1.3),
        ),
        if (left != null) ...[
          const SizedBox(height: 4),
          Text(left,
              style: numbers(13, weight: FontWeight.w400, color: p.muted)),
        ],
      ],
    );
  }

  List<Widget> _daySection(
    Palette p,
    RegionSchedule schedule,
    int day,
    DaySchedule sch,
    List<PowerInterval> intervals,
  ) {
    final dayEnd = day + 86400;
    final off = intervals
        .where(
            (iv) => iv.power != Power.on && iv.start < dayEnd && iv.end > day)
        .toList();
    final heading = day == kyivToday(_now)
        ? tr('Сьогодні')
        : day > kyivToday(_now)
            ? tr('Завтра')
            : '';

    return [
      const SizedBox(height: 36),
      Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Text(heading, style: display(20, color: p.ink)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              kyivDate(day),
              overflow: TextOverflow.ellipsis,
              style: body(14, color: p.muted),
            ),
          ),
        ],
      ),
      const SizedBox(height: 14),
      DayStrip(day: sch, now: _now),
      const SizedBox(height: 14),
      if (off.isEmpty)
        Text(tr('Відключень немає'), style: body(15, color: p.muted))
      else ...[
        for (final iv in off)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: p.line)),
            ),
            child: Row(children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: p.of(iv.power),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                '${kyivTime(iv.start < day ? day : iv.start)} – '
                '${iv.end >= dayEnd ? '24:00' : kyivTime(iv.end)}',
                style: numbers(16.5, color: iv.end <= _now ? p.muted : p.ink),
              ),
              const Spacer(),
              Text(
                iv.power == Power.maybe
                    ? tr('можливо')
                    : formatDuration((iv.end > dayEnd ? dayEnd : iv.end) -
                        (iv.start < day ? day : iv.start)),
                style: numbers(14, weight: FontWeight.w400, color: p.muted),
              ),
            ]),
          ),
        const SizedBox(height: 10),
        Text(
          tr('Разом без світла: {0}', [formatDuration(sch.offSeconds)]),
          style: body(13.5, color: p.muted),
        ),
      ],
    ];
  }
}

/// Екстрені відключення: червона картка над графіком.
class EmergencyCard extends StatelessWidget {
  const EmergencyCard({super.key, required this.text, this.onDismiss});
  final String text;
  final VoidCallback? onDismiss;

  static const red = Color(0xFFD9442E);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
      decoration: BoxDecoration(
        color: red,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Icon(CupertinoIcons.exclamationmark_triangle_fill, color: Colors.white, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(tr('ЕКСТРЕНІ ВІДКЛЮЧЕННЯ'),
                  style: label(Colors.white.withValues(alpha: 0.9))),
            ),
          ]),
          const SizedBox(height: 10),
          Text(text, style: body(15.5, color: Colors.white, height: 1.4)),
          const SizedBox(height: 10),
          Text(
            tr('Світло можуть вимикати поза графіком. Якщо у вас світло є — закрийте це повідомлення.'),
            style: body(13, color: Colors.white.withValues(alpha: 0.85), height: 1.35),
          ),
          if (onDismiss != null) ...[
            const SizedBox(height: 14),
            Pressable(
              onTap: onDismiss!,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(CupertinoIcons.lightbulb_fill, size: 15, color: red),
                  const SizedBox(width: 6),
                  Text(tr('Світло є — закрити'),
                      style: body(14, weight: FontWeight.w600, color: red)),
                ]),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _NoticeCard extends StatelessWidget {
  const _NoticeCard({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
      decoration: BoxDecoration(
        color: p.dark,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tr('ЗАРАЗ ДЛЯ ВАШОГО БУДИНКУ'), style: label(p.light)),
          const SizedBox(height: 8),
          Text(text, style: body(15.5, color: Colors.white, height: 1.4)),
        ],
      ),
    );
  }
}

class _NextCard extends StatelessWidget {
  const _NextCard(
      {required this.title, required this.value, required this.note});

  final String title;
  final String value;
  final String note;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: p.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: label(p.muted)),
          const SizedBox(height: 10),
          Text(value,
              style: display(26, weight: FontWeight.w500, color: p.ink)
                  .copyWith(
                      fontFeatures: const [FontFeature.tabularFigures()])),
          const SizedBox(height: 6),
          Text(note, style: body(14, color: p.muted)),
        ],
      ),
    );
  }
}

class _TextButton extends StatelessWidget {
  const _TextButton(
      {required this.text, required this.onTap, this.filled = false});

  final String text;
  final VoidCallback onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Pressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        decoration: BoxDecoration(
          color: filled ? p.ink : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: filled ? p.ink : p.line),
        ),
        child: Text(
          text,
          style: body(15.5,
              weight: FontWeight.w500, color: filled ? p.paper : p.ink),
        ),
      ),
    );
  }
}
