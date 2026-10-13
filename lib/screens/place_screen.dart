import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../address.dart';
import '../models.dart';
import '../places.dart';
import '../regions.dart';
import '../sources/schedule_service.dart';
import '../theme.dart';
import '../widgets/day_strip.dart';
import '../widgets/dial.dart';
import '../widgets/pressable.dart';
import 'address_screen.dart';
import 'all_queues_screen.dart';
import 'places_screen.dart' show askPlaceName;
import 'web_page_screen.dart';

/// Графік одного збереженого місця.
class PlaceScreen extends StatefulWidget {
  const PlaceScreen({super.key, required this.placeId});
  final String placeId;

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
    if (oblast == null || _address == null || !oblast.nativeSchedule || _loading) {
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
      setState(() {
        _result = result;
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
        oblastId: r.oblast.id, address: r.address, clearAddress: r.address == null);
    await PlaceStore.instance.update(updated);
    setState(() {
      _place = updated;
      _oblast = r.oblast;
      _address = r.address;
      _result = null;
      _error = null;
    });
    if (r.address == null && r.oblast.imageUrl == null) {
      // Графік лише на сайті обленерго — одразу показуємо його сторінку.
      if (mounted) {
        await openOfficialPage(context, r.oblast.company, r.oblast.webUrl);
      }
      return;
    }
    await _load();
  }

  Future<void> _openAllQueues() async {
    await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) => AllQueuesScreen(
          schedule: _result!.schedule,
          regionName: _oblast!.name,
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
        title: Text('Видалити «${_place?.name}»?'),
        content: const Text('Графік зникне зі списку. Додати його можна знову.'),
        actions: [
          CupertinoDialogAction(child: const Text('Скасувати'), onPressed: () => Navigator.pop(c, false)),
          CupertinoDialogAction(
              isDestructiveAction: true,
              child: const Text('Видалити'),
              onPressed: () => Navigator.pop(c, true)),
        ],
      ),
    );
    if (ok != true || _place == null) return;
    await PlaceStore.instance.remove(_place!.id);
    if (mounted) Navigator.pop(context);
  }

  void _menu() {
    showCupertinoModalPopup<void>(
      context: context,
      builder: (c) => CupertinoActionSheet(
        title: Text(_place?.name ?? ''),
        actions: [
          CupertinoActionSheetAction(
              onPressed: () {
                Navigator.pop(c);
                _rename();
              },
              child: const Text('Перейменувати')),
          CupertinoActionSheetAction(
              onPressed: () {
                Navigator.pop(c);
                _changeAddress();
              },
              child: const Text('Змінити адресу чи чергу')),
          CupertinoActionSheetAction(
              isDestructiveAction: true,
              onPressed: () {
                Navigator.pop(c);
                _delete();
              },
              child: const Text('Видалити')),
        ],
        cancelButton: CupertinoActionSheetAction(
            onPressed: () => Navigator.pop(c), child: const Text('Скасувати')),
      ),
    );
  }

  Widget _topBar(Palette p) => Padding(
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
        child: Row(children: [
          Pressable(
            onTap: () => Navigator.maybePop(context),
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(CupertinoIcons.back, color: p.ink, size: 22),
                const SizedBox(width: 2),
                Text('Графіки', style: body(16, color: p.ink)),
              ]),
            ),
          ),
          const Spacer(),
          Pressable(
            onTap: _menu,
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Icon(CupertinoIcons.ellipsis_circle, color: p.ink, size: 24),
            ),
          ),
        ]),
      );

  Widget _header(Palette p, Oblast? oblast) {
    final a = _address;
    final hasLine = a != null && a.hasAddress;
    final title = hasLine ? a.line : (oblast?.title ?? 'Оберіть');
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
                  Text((_place?.name ?? (hasLine ? 'Адреса' : 'Область')).toUpperCase(),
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
                  Text('ЧЕРГА', style: label(p.muted).copyWith(fontSize: 10)),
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
        Text('Коли вимкнуть світло', style: display(28, color: p.ink)),
        const SizedBox(height: 12),
        Text(
          'Введіть адресу — і побачите графік відключень саме для вашого будинку.',
          style: body(16, color: p.muted),
        ),
        const SizedBox(height: 24),
        _TextButton(text: 'Ввести адресу', onTap: _changeAddress, filled: true),
      ];
    }

    if (oblast.imageUrl != null && _address == null) return _imageOnly(p, oblast);
    if (!oblast.nativeSchedule && !oblast.needsAddress) {
      return _officialOnly(p, oblast);
    }

    if (_address == null) {
      return [
        const SizedBox(height: 120),
        Text('Вкажіть адресу', style: display(28, color: p.ink)),
        const SizedBox(height: 24),
        _TextButton(text: 'Ввести адресу', onTap: _changeAddress, filled: true),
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
              child: Text('Завантажуємо графік з сайту DTEK…',
                  style: body(14, color: p.muted)),
            ),
          ],
        ];
      }
      if (oblast.imageUrl != null) return _imageOnly(p, oblast);
      return [
        const SizedBox(height: 80),
        Text('Не вийшло\nзавантажити', style: display(26, color: p.ink)),
        const SizedBox(height: 12),
        Text(_error!, style: body(14, color: p.muted)),
        const SizedBox(height: 24),
        Wrap(spacing: 10, runSpacing: 10, children: [
          _TextButton(text: 'Ще раз', onTap: _load, filled: true),
          _TextButton(
            text: 'Офіційний сайт',
            onTap: () =>
                openOfficialPage(context, oblast.company, oblast.webUrl),
          ),
        ]),
      ];
    }

    final schedule = result.schedule;
    final queue = _queue;
    final widgets = <Widget>[];

    if (result.fromCache) {
      widgets.add(Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text(
          'Немає зʼєднання — показано збережений графік.',
          style: body(13.5, color: p.muted),
        ),
      ));
    }

    if (result.notice != null) {
      widgets.add(const SizedBox(height: 16));
      widgets.add(_NoticeCard(text: result.notice!));
    }

    if (!oblast.nativeSchedule) {
      widgets.addAll(_noScheduleSource(p, oblast, result));
    } else if (schedule.days.isEmpty) {
      widgets.addAll(_noOutages(p, schedule));
    } else if (queue == null || !schedule.queueNames.containsKey(queue)) {
      widgets.addAll(_queueMissing(p));
    } else {
      widgets.addAll(_queueView(p, schedule, queue));
    }

    widgets.add(const SizedBox(height: 40));
    widgets.add(Text(
      'Дані: ${schedule.source}'
      '${schedule.updated.isEmpty ? '' : '\nОновлено ${schedule.updated}'}',
      style: body(12, color: p.muted, height: 1.5),
    ));
    return widgets;
  }

  List<Widget> _officialOnly(Palette p, Oblast oblast) {
    return [
      const SizedBox(height: 72),
      Text('Графік — на сайті\n${oblast.company}',
          style: display(26, color: p.ink)),
      const SizedBox(height: 14),
      Text(
        oblast.note ??
            'Обленерго публікує графік лише на своєму сайті. Він відкриється '
                'тут, у застосунку.',
        style: body(15.5, color: p.muted),
      ),
      if (oblast.queueHelpUrl != null) ...[
        const SizedBox(height: 12),
        _TextButton(
          text: 'Список адрес за чергами',
          onTap: () => openOfficialPage(
              context, 'Черги за адресами', oblast.queueHelpUrl!),
        ),
      ],
      const SizedBox(height: 24),
      _TextButton(
        text: 'Відкрити графік',
        filled: true,
        onTap: () => openOfficialPage(context, oblast.company, oblast.webUrl),
      ),
    ];
  }

  /// Чернігів: години ГПВ лише картинкою — показуємо її в застосунку.
  List<Widget> _imageOnly(Palette p, Oblast oblast) {
    return [
      const SizedBox(height: 24),
      Text('Графік ГПВ', style: display(26, color: p.ink)),
      const SizedBox(height: 10),
      if (oblast.note != null)
        Text(oblast.note!, style: body(15, color: p.muted)),
      const SizedBox(height: 18),
      ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: InteractiveViewer(
          maxScale: 5,
          child: Image.network(
            oblast.imageUrl!,
            fit: BoxFit.contain,
            loadingBuilder: (_, child, progress) => progress == null
                ? child
                : const Padding(
                    padding: EdgeInsets.all(48),
                    child: Center(child: CupertinoActivityIndicator()),
                  ),
            errorBuilder: (_, __, ___) => Padding(
              padding: const EdgeInsets.all(24),
              child: Text('Не вдалося завантажити картинку.',
                  style: body(14, color: p.muted)),
            ),
          ),
        ),
      ),
      const SizedBox(height: 18),
      _TextButton(
        text: 'Сайт обленерго',
        onTap: () => openOfficialPage(context, oblast.company, oblast.webUrl),
      ),
    ];
  }

  /// Хмельниччина: графіка немає, є черга й поточні відключення за адресою.
  List<Widget> _noScheduleSource(Palette p, Oblast oblast, LoadResult r) {
    return [
      const SizedBox(height: 28),
      Text(
        r.notice == null ? 'Зараз відключень\nза адресою немає' : 'Є відключення',
        style: display(26, color: p.ink),
      ),
      const SizedBox(height: 12),
      if (oblast.note != null) Text(oblast.note!, style: body(15, color: p.muted)),
      const SizedBox(height: 20),
      _TextButton(
        text: 'Сайт обленерго',
        onTap: () => openOfficialPage(context, oblast.company, oblast.webUrl),
      ),
    ];
  }

  List<Widget> _noOutages(Palette p, RegionSchedule schedule) {
    final day = schedule.today == 0 ? _now - _now % 86400 : schedule.today;
    return [
      const SizedBox(height: 28),
      Center(
        child: DayDial(
          day: DaySchedule(day, List.filled(48, Power.on)),
          now: _now,
          child: _dialCenter(p, 'Світло є', 'відключень не\nзаплановано', null),
        ),
      ),
      const SizedBox(height: 28),
      Text(
        'Зараз графік відключень для вашої адреси не діє. '
        'Якщо він зʼявиться — потягніть екран вниз, щоб оновити.',
        style: body(15, color: p.muted),
      ),
    ];
  }

  List<Widget> _queueMissing(Palette p) {
    return [
      const SizedBox(height: 64),
      Text('Черги ${queueShort(_queue ?? '')}\nнемає в графіку',
          style: display(26, color: p.ink)),
      const SizedBox(height: 12),
      Text(
        'Графік опубліковано, але вашої черги в ньому немає — '
        'найімовірніше, відключень для неї не заплановано.',
        style: body(15.5, color: p.muted),
      ),
      const SizedBox(height: 24),
      _TextButton(text: 'Усі черги', onTap: _openAllQueues),
    ];
  }

  List<Widget> _queueView(Palette p, RegionSchedule schedule, String queue) {
    final intervals = schedule.intervalsFor(queue);
    final status = QueueStatus.compute(intervals, _now);
    final current = status.current;

    // Циферблат показує день, у якому ми зараз; якщо такого немає — перший.
    final dialDayKey = schedule.sortedDays.lastWhere(
      (d) => d <= _now,
      orElse: () => schedule.sortedDays.first,
    );
    final dialDay = schedule.days[dialDayKey]![queue];

    String title;
    String subtitle;
    String? left;
    if (current == null) {
      title = 'Невідомо';
      subtitle = 'графік на зараз\nще не опубліковано';
    } else {
      final ends = current.end;
      final endsText = _isLastSlot(intervals, current)
          ? 'до кінця графіка'
          : 'до ${kyivTime(ends)}';
      switch (current.power) {
        case Power.on:
          title = 'Світло є';
        case Power.off:
          title = 'Світла немає';
        case Power.maybe:
          title = 'Можливо';
      }
      subtitle = current.power == Power.off
          ? 'увімкнуть о ${kyivTime(ends)}'
          : endsText;
      left = 'ще ${formatDuration(ends - _now)}';
    }

    final widgets = <Widget>[
      const SizedBox(height: 28),
      if (dialDay != null)
        Center(
          child: DayDial(
            day: dialDay,
            now: _now,
            child: _dialCenter(p, title, subtitle, left),
          ),
        ),
      const SizedBox(height: 28),
    ];

    final next = status.nextOff;
    if (current?.power != Power.off) {
      widgets.add(_NextCard(
        title: 'НАСТУПНЕ ВІДКЛЮЧЕННЯ',
        value: next == null
            ? 'Не заплановано'
            : '${kyivTime(next.start)} – ${kyivTime(next.end)}',
        note: next == null
            ? 'в опублікованому графіку'
            : '${_dayWord(schedule, next.start)} · ${formatDuration(next.duration)}'
                ' · через ${formatDuration(next.start - _now)}',
      ));
    }

    for (final day in schedule.sortedDays) {
      final sch = schedule.days[day]![queue];
      if (sch == null || day + 86400 <= _now) continue;
      if (!Settings.instance.showTomorrow && day > schedule.today) continue;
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
          Text('Графік усіх черг',
              style: body(16, weight: FontWeight.w500, color: p.ink)),
          const Spacer(),
          Icon(CupertinoIcons.chevron_right, size: 16, color: p.muted),
        ]),
      ),
    ));
    return widgets;
  }

  bool _isLastSlot(List<PowerInterval> intervals, PowerInterval iv) =>
      identical(intervals.last, iv);

  String _dayWord(RegionSchedule schedule, int t) {
    final dayStart =
        schedule.sortedDays.lastWhere((d) => d <= t, orElse: () => t);
    if (dayStart == schedule.today) return 'сьогодні';
    if (dayStart > schedule.today) return 'завтра';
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
    final heading = day == schedule.today
        ? 'Сьогодні'
        : day > schedule.today
            ? 'Завтра'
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
        Text('Відключень немає', style: body(15, color: p.muted))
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
                    ? 'можливо'
                    : formatDuration((iv.end > dayEnd ? dayEnd : iv.end) -
                        (iv.start < day ? day : iv.start)),
                style: numbers(14, weight: FontWeight.w400, color: p.muted),
              ),
            ]),
          ),
        const SizedBox(height: 10),
        Text(
          'Разом без світла: ${formatDuration(sch.offSeconds)}',
          style: body(13.5, color: p.muted),
        ),
      ],
    ];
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
          Text('ЗАРАЗ ДЛЯ ВАШОГО БУДИНКУ', style: label(p.light)),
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
