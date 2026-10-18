import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../address.dart';
import '../models.dart';
import '../regions.dart';
import '../sources/address_source.dart';
import '../sources/dtek_bridge.dart';
import '../sources/regional.dart';
import '../theme.dart';
import '../widgets/pressable.dart';
import '../i18n.dart';

/// Результат вибору: область і, якщо треба, адреса / черга.
class AddressResult {
  final Oblast oblast;
  final SavedAddress? address;
  const AddressResult(this.oblast, this.address);
}

Future<AddressResult?> pickAddress(BuildContext context) =>
    Navigator.push<AddressResult>(
      context,
      MaterialPageRoute(builder: (_) => const OblastScreen()),
    );

AddressSource? addressSourceFor(Oblast o) => switch (o.kind) {
      RegionKind.yasno => YasnoAddressSource(o),
      RegionKind.dtek => DtekBridge.supported ? DtekAddressSource(o) : null,
      RegionKind.native =>
        o.addressSearch ? regionalProvider(o.id)?.address : null,
      RegionKind.web => null,
    };

class _TopBar extends StatelessWidget {
  const _TopBar();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Align(
      alignment: Alignment.centerLeft,
      child: Pressable(
        onTap: () => Navigator.maybePop(context),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 16, 8),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(CupertinoIcons.back, color: p.ink, size: 22),
            const SizedBox(width: 2),
            Text(tr('Назад'), style: body(16, color: p.ink)),
          ]),
        ),
      ),
    );
  }
}

class _Search extends StatelessWidget {
  const _Search({
    super.key,
    required this.controller,
    required this.placeholder,
    required this.onChanged,
    this.onSubmitted,
    this.autofocus = false,
  });

  final TextEditingController controller;
  final String placeholder;
  final ValueChanged<String> onChanged;
  final ValueChanged<String>? onSubmitted;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return CupertinoSearchTextField(
      controller: controller,
      autofocus: autofocus,
      placeholder: placeholder,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      style: body(16.5, color: p.ink),
      placeholderStyle: body(16.5, color: p.muted),
      backgroundColor: p.surface,
      itemColor: p.muted,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
      borderRadius: BorderRadius.circular(12),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(
      {required this.title, this.subtitle, required this.onTap, this.trailing});

  final String title;
  final String? subtitle;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Pressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration:
            BoxDecoration(border: Border(bottom: BorderSide(color: p.line))),
        child: Row(children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: body(16.5, weight: FontWeight.w500, color: p.ink)),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(subtitle!, style: body(13, color: p.muted)),
                ],
              ],
            ),
          ),
          trailing ??
              Icon(CupertinoIcons.chevron_right, size: 15, color: p.muted),
        ]),
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading({required this.over, required this.title, this.subtitle});
  final String over;
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (over.isNotEmpty) ...[
          Text(over.toUpperCase(), style: label(p.muted)),
          const SizedBox(height: 6),
        ],
        Text(title, style: display(30, color: p.ink)),
        if (subtitle != null) ...[
          const SizedBox(height: 8),
          Text(subtitle!, style: body(15.5, color: p.muted)),
        ],
      ],
    );
  }
}

// ===========================================================================
// Крок 1: область

class OblastScreen extends StatefulWidget {
  const OblastScreen({super.key});

  @override
  State<OblastScreen> createState() => _OblastScreenState();
}

class _OblastScreenState extends State<OblastScreen> {
  final _search = TextEditingController();
  String _q = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _choose(Oblast o, {String? city}) async {
    SavedAddress? address;
    final source = addressSourceFor(o);
    if (o.needsAddress) {
      // Головний шлях — просто номер черги; адреса — лише якщо без неї ніяк.
      address = await Navigator.push<SavedAddress>(
        context,
        MaterialPageRoute(
          builder: (_) => o.requiresAddress && source != null
              ? AddressSearchScreen(oblast: o, source: source, city: city)
              : QueuePickScreen(oblast: o, addressSource: source, city: city),
        ),
      );
      if (address == null) return;
    }
    if (mounted) Navigator.pop(context, AddressResult(o, address));
  }

  String _subtitle(Oblast o) {
    if (o.requiresAddress) return tr('{0} · за адресою', [o.company]);
    if (o.needsAddress) return o.company;
    return tr('{0} · графік на сайті', [o.company]);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final q = _q.toLowerCase();
    final list = oblasts
        .where((o) =>
            q.isEmpty ||
                o.name.toLowerCase().contains(q) ||
                o.title.toLowerCase().contains(q))
        .toList();
    // Міста: без пошуку — обласні центри, з пошуком — усі збіги.
    final cityList = cities
        .where((c) => q.isEmpty
            ? c.center
            : c.name.toLowerCase().contains(q) || c.latin.toLowerCase().contains(q))
        .toList()
      ..sort((a, b) => a.title.compareTo(b.title));

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: CustomScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          physics: const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics()),
          slivers: [
            if (Navigator.canPop(context))
              const SliverToBoxAdapter(child: _TopBar()),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _Heading(
                      over: '',
                      title: tr('Де ви живете?'),
                      subtitle: tr('Оберіть область чи місто — далі знайдемо ваш будинок.'),
                    ),
                    const SizedBox(height: 20),
                    _Search(
                      controller: _search,
                      placeholder: tr('Область або місто'),
                      onChanged: (v) => setState(() => _q = v.trim()),
                    ),
                    const SizedBox(height: 8),
                  ],
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
              sliver: SliverList.list(children: [
                if (list.isNotEmpty && cityList.isNotEmpty)
                  _SectionLabel(tr('ОБЛАСТІ')),
                for (final o in list)
                  _Row(
                    title: o.title,
                    subtitle: _subtitle(o),
                    trailing: o.needsAddress
                        ? null
                        : Icon(CupertinoIcons.globe, size: 16, color: p.muted),
                    onTap: () => _choose(o),
                  ),
                if (cityList.isNotEmpty) _SectionLabel(tr('МІСТА')),
                for (final c in cityList)
                  _Row(
                    title: c.title,
                    subtitle: '${c.oblast.title} · ${c.oblast.company}',
                    trailing: c.oblast.needsAddress
                        ? null
                        : Icon(CupertinoIcons.globe, size: 16, color: p.muted),
                    onTap: () => _choose(c.oblast, city: c.name),
                  ),
              ]),
            ),
          ],
        ),
      ),
    );
  }
}

// ===========================================================================
// Крок 2: пошук адреси (рівні задає джерело)

class AddressSearchScreen extends StatefulWidget {
  const AddressSearchScreen(
      {super.key, required this.oblast, required this.source, this.city});
  final Oblast oblast;
  final AddressSource source;

  /// Місто, обране у списку: одразу шукаємо його на першому кроці.
  final String? city;

  @override
  State<AddressSearchScreen> createState() => _AddressSearchScreenState();
}

class _AddressSearchScreenState extends State<AddressSearchScreen> {
  AddressSource get _source => widget.source;
  final _search = TextEditingController();

  int _level = 0;
  final _chosen = <AddressOption>[];

  List<AddressOption> _results = const [];
  bool _loading = false;
  bool _firstLoad = true;
  String? _error;
  Timer? _debounce;
  int _request = 0;

  AddressLevel get _lv => _source.levels[_level];

  @override
  void initState() {
    super.initState();
    final city = widget.city;
    if (city != null && _lv.title == 'Населений пункт') {
      _search.text = city;
      _query(city);
    } else {
      _query('');
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onChanged(String v) {
    _debounce?.cancel();
    _debounce = Timer(
      Duration(milliseconds: _source.isLocal || _lv.freeText ? 0 : 350),
      () => _query(v),
    );
  }

  Future<void> _query(String q) async {
    final id = ++_request;
    if (q.trim().length < _lv.minQuery) {
      setState(() {
        _results = const [];
        _loading = false;
        _error = null;
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final r = await _source.options(_level, _chosen, q);
      if (!mounted || id != _request) return;
      setState(() {
        _results = r;
        _firstLoad = false;
      });
      // Єдиний варіант без назви (село без вулиць) — одразу далі.
      if (r.length == 1 && r.first.id.isEmpty && !_lv.grid) _pick(r.first);
    } catch (e) {
      if (!mounted || id != _request) return;
      setState(() => _error = '$e'.replaceFirst('Exception: ', ''));
    } finally {
      if (mounted && id == _request) setState(() => _loading = false);
    }
  }

  void _goTo(int level) {
    _search.clear();
    setState(() {
      _level = level;
      _chosen.removeRange(level, _chosen.length);
      _results = const [];
    });
    _query('');
  }

  Future<void> _pick(AddressOption o) async {
    if (_level < _source.levels.length - 1) {
      _chosen.add(o);
      _goTo(_level + 1);
      return;
    }
    await _finish([..._chosen, o]);
  }

  Future<void> _finish(List<AddressOption> path) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final queue = await _source.queue(path);
      if (!mounted) return;
      if (queue == null) {
        // Обленерго не повернуло черги — обираємо вручну.
        final manual = await Navigator.push<SavedAddress>(
          context,
          MaterialPageRoute(
            builder: (_) => QueuePickScreen(
              oblast: widget.oblast,
              path: path,
              reason: tr('Обленерго не повернуло черги для цієї адреси. Оберіть її вручну — номер є в офіційному списку адрес.'),
            ),
          ),
        );
        if (manual != null && mounted) Navigator.pop(context, manual);
        return;
      }
      final address =
          SavedAddress(oblastId: widget.oblast.id, path: path, queue: queue);
      // Показуємо знайдену чергу, перш ніж зберегти.
      final ok = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
            builder: (_) =>
                QueueFoundScreen(oblast: widget.oblast, address: address)),
      );
      if (ok == true && mounted) Navigator.pop(context, address);
    } on NotInQueueException catch (e) {
      if (mounted) setState(() => _error = '$e');
    } catch (e) {
      if (mounted) {
        setState(() => _error = '$e'.replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    return PopScope(
      canPop: _level == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _level > 0) _goTo(_level - 1);
      },
      child: Scaffold(
        body: SafeArea(
          bottom: false,
          child: CustomScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            physics: const BouncingScrollPhysics(
                parent: AlwaysScrollableScrollPhysics()),
            slivers: [
              const SliverToBoxAdapter(child: _TopBar()),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _Heading(over: widget.oblast.title, title: tr(_lv.title)),
                      if (_chosen.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Wrap(spacing: 8, runSpacing: 8, children: [
                          for (var i = 0; i < _chosen.length; i++)
                            if (_chosen[i].label.isNotEmpty &&
                                _chosen[i].id.isNotEmpty)
                              _Crumb(
                                  text: _chosen[i].label,
                                  onTap: () => _goTo(i)),
                        ]),
                      ],
                      const SizedBox(height: 18),
                      _Search(
                        key: ValueKey(_level),
                        controller: _search,
                        placeholder: tr(_lv.placeholder),
                        onChanged: _onChanged,
                        onSubmitted: _lv.freeText ? (v) => _query(v) : null,
                        autofocus: !_source.isLocal || _level > 0,
                      ),
                      const SizedBox(height: 8),
                      if (_error != null)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Text(_error!, style: body(14.5, color: p.ink)),
                        ),
                    ],
                  ),
                ),
              ),
              ..._resultsSliver(p),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _resultsSliver(Palette p) {
    if (_loading && (_results.isEmpty || _lv.grid)) {
      return [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(top: 48),
            child: Column(children: [
              const CupertinoActivityIndicator(radius: 12),
              if (_source.loadingHint != null && _firstLoad) ...[
                const SizedBox(height: 14),
                Text(_source.loadingHint!, style: body(14, color: p.muted)),
              ],
            ]),
          ),
        ),
      ];
    }

    if (_results.isEmpty) {
      final q = _search.text.trim();
      final hint = q.length < _lv.minQuery
          ? (_lv.freeText
              ? tr('Введіть назву повністю, без скорочень.')
              : tr('Почніть вводити — підкажемо варіанти.'))
          : tr('Нічого не знайдено.');
      return [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
          sliver: SliverToBoxAdapter(
              child: Text(hint, style: body(15, color: p.muted))),
        ),
      ];
    }

    if (_lv.grid) {
      return [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
          sliver: SliverToBoxAdapter(
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final h in _results.take(400))
                  Pressable(
                    onTap: () => _pick(h),
                    child: Container(
                      constraints: const BoxConstraints(minWidth: 64),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 14),
                      decoration: BoxDecoration(
                        color: p.surface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: p.line),
                      ),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Text(
                          h.label,
                          textAlign: TextAlign.center,
                          style:
                              body(16, weight: FontWeight.w500, color: p.ink),
                        ),
                        // Черга видна одразу, якщо обленерго віддає її в списку будинків.
                        if (AddressSource.queueOf(h) case final q?) ...[
                          const SizedBox(height: 2),
                          Text(
                            q == 'NONE' ? tr('не вимик.') : queueShort(q),
                            style: numbers(12,
                                weight: FontWeight.w400, color: p.muted),
                          ),
                        ],
                      ]),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ];
    }

    return [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
        sliver: SliverList.builder(
          itemCount: _results.length,
          itemBuilder: (_, i) => _Row(
            title: _lv.freeText
                ? tr('Шукати «{0}»', [_results[i].label])
                : _results[i].label,
            subtitle: (_results[i].extra['otg'] as String?)?.isNotEmpty == true
                ? tr('{0} громада', [_results[i].extra['otg']])
                : null,
            onTap: () => _pick(_results[i]),
          ),
        ),
      ),
    ];
  }
}

class _Crumb extends StatelessWidget {
  const _Crumb({required this.text, required this.onTap});
  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Pressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: p.line),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Flexible(
            child: Text(text,
                overflow: TextOverflow.ellipsis,
                style: body(13.5, color: p.ink)),
          ),
          const SizedBox(width: 4),
          Icon(CupertinoIcons.xmark, size: 12, color: p.muted),
        ]),
      ),
    );
  }
}

// ===========================================================================
// Ручний вибір черги (області без пошуку за адресою)

class QueuePickScreen extends StatelessWidget {
  const QueuePickScreen({
    super.key,
    required this.oblast,
    this.path = const [],
    this.reason,
    this.addressSource,
    this.city,
  });

  final Oblast oblast;
  final List<AddressOption> path;
  final String? reason;

  /// Місто з короткого списку — підставляємо в пошук адреси.
  final String? city;

  /// Є пошук за адресою — показуємо його як запасний варіант.
  final AddressSource? addressSource;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final queues = oblast.queueList;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          physics: const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics()),
          padding: const EdgeInsets.fromLTRB(0, 0, 0, 40),
          children: [
            const _TopBar(),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _Heading(
                    over: oblast.title,
                    title: tr('Ваша черга'),
                    subtitle: reason ??
                        tr('Оберіть номер своєї черги — і побачите графік з сайту {0}.', [oblast.company]),
                  ),
                  if (addressSource != null) ...[
                    const SizedBox(height: 14),
                    Pressable(
                      onTap: () async {
                        final a = await Navigator.push<SavedAddress>(
                          context,
                          MaterialPageRoute(
                            builder: (_) => AddressSearchScreen(
                                oblast: oblast, source: addressSource!, city: city),
                          ),
                        );
                        if (a != null && context.mounted) {
                          Navigator.pop(context, a);
                        }
                      },
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(CupertinoIcons.search, size: 16, color: p.ink),
                        const SizedBox(width: 6),
                        Text(tr('Не знаю чергу — знайти за адресою'),
                            style: body(15.5,
                                    weight: FontWeight.w600, color: p.ink)
                                .copyWith(
                                    decoration: TextDecoration.underline)),
                      ]),
                    ),
                  ],
                  const SizedBox(height: 22),
                  LayoutBuilder(builder: (context, c) {
                    const cols = 4;
                    const gap = 8.0;
                    final w = (c.maxWidth - gap * (cols - 1)) / cols;
                    return Wrap(
                      spacing: gap,
                      runSpacing: gap,
                      children: [
                        for (final q in queues)
                          Pressable(
                            onTap: () async {
                              final a = SavedAddress(
                                  oblastId: oblast.id, path: path, queue: q);
                              Navigator.pop(context, a);
                            },
                            child: Container(
                              width: w,
                              height: 56,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: p.surface,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: p.line),
                              ),
                              child: Text(queueShort(q),
                                  style: display(17,
                                      weight: FontWeight.w500, color: p.ink)),
                            ),
                          ),
                      ],
                    );
                  }),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ===========================================================================
// Знайдена черга: показуємо її перед збереженням

class QueueFoundScreen extends StatelessWidget {
  const QueueFoundScreen(
      {super.key, required this.oblast, required this.address});
  final Oblast oblast;
  final SavedAddress address;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final word = oblast.id == 'chernivtsi' ? tr('група') : tr('черга');
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _TopBar(),
              const Spacer(),
              Text(address.line.toUpperCase(), style: label(p.muted)),
              if (address.place.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(address.place, style: body(15, color: p.muted)),
              ],
              const SizedBox(height: 18),
              Text(tr('Ваша {0}', [word]), style: display(26, color: p.ink)),
              const SizedBox(height: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 28, vertical: 18),
                decoration: BoxDecoration(
                  color: p.light,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Text(
                  queueShort(address.queue),
                  style: display(64, weight: FontWeight.w700, color: p.onLight),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                tr('Номер визначено за базою {0}. Графік саме для цієї черги буде на головному екрані.', [oblast.company]),
                style: body(15.5, color: p.muted),
              ),
              const Spacer(flex: 2),
              Pressable(
                onTap: () => Navigator.pop(context, true),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                      color: p.ink, borderRadius: BorderRadius.circular(16)),
                  child: Text(tr('Зберегти'),
                      style:
                          body(16.5, weight: FontWeight.w600, color: p.paper)),
                ),
              ),
              const SizedBox(height: 10),
              Pressable(
                onTap: () => Navigator.pop(context, false),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  alignment: Alignment.center,
                  child: Text(tr('Обрати інший будинок'),
                      style: body(15.5, color: p.ink)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 18, 0, 6),
        child: Text(text, style: label(context.palette.muted)),
      );
}
