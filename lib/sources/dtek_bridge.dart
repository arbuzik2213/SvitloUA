import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// Сайти DTEK закриті Incapsula: звичайний HTTP-запит отримує заглушку.
/// Тому відкриваємо сторінку в невидимому WebView — він проходить перевірку
/// як звичайний браузер — і виконуємо запити зсередини сторінки.
class DtekBridge {
  DtekBridge._();
  static final instance = DtekBridge._();

  /// У фоновому завданні немає екрана, тож і WebView — вимикаємо міст.
  static bool disabled = false;

  static bool get supported =>
      !disabled &&
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  WebViewController? _controller;
  String? _url;
  bool _ready = false;
  final _pending = <int, Completer<dynamic>>{};
  var _seq = 0;
  Future<void> _queue = Future.value();

  /// Секрет сесії: відповідь приймаємо лише з ним, щоб сторонні скрипти
  /// чи iframe на сторінці не могли підсунути вигаданий графік.
  final _secret = List.generate(4, (_) => Random.secure().nextInt(1 << 32).toRadixString(16)).join();

  /// Куди можна ходити невидимому браузеру (лише https і сайти DTEK
  /// та Чернігівобленерго); решта переходів блокується.
  static bool allowedUrl(String url) {
    final u = Uri.tryParse(url);
    if (u == null) return false;
    if (u.scheme == 'about' || u.scheme == 'data' || u.scheme == 'blob') return true;
    if (u.scheme != 'https') return false;
    final h = u.host;
    return RegExp(r'(^|\.)dtek-[a-z]+\.com\.ua$').hasMatch(h) ||
        h == 'chernihivoblenergo.com.ua' ||
        h.endsWith('.chernihivoblenergo.com.ua');
  }

  WebViewController get controller => _controller ??= WebViewController()
    ..setJavaScriptMode(JavaScriptMode.unrestricted)
    ..addJavaScriptChannel('SvitloBridge', onMessageReceived: _onMessage)
    ..setNavigationDelegate(NavigationDelegate(
      // Incapsula перезавантажує сторінку після перевірки — скидаємо готовність.
      onPageStarted: (_) => _ready = false,
      // Лише головна сторінка: iframe перевірки Incapsula не чіпаємо.
      onNavigationRequest: (r) => !r.isMainFrame || allowedUrl(r.url)
          ? NavigationDecision.navigate
          : NavigationDecision.prevent,
    ));

  void _onMessage(JavaScriptMessage m) {
    final Map<String, dynamic> msg;
    try {
      msg = jsonDecode(m.message) as Map<String, dynamic>;
    } catch (_) {
      return;
    }
    if (msg['k'] != _secret) return;
    final c = _pending.remove(msg['id']);
    if (c == null || c.isCompleted) return;
    if (msg['ok'] == true) {
      c.complete(msg['data']);
    } else {
      c.completeError(Exception('${msg['data']}'));
    }
  }

  /// Виконує JS-вираз (можна Promise) на сторінці й повертає результат як JSON.
  Future<dynamic> _eval(String expr,
      {Duration timeout = const Duration(seconds: 20)}) {
    final id = ++_seq;
    final c = Completer<dynamic>();
    _pending[id] = c;
    controller.runJavaScript('''
(async () => {
  try {
    const r = await ($expr);
    SvitloBridge.postMessage(JSON.stringify({k: '$_secret', id: $id, ok: true, data: r === undefined ? null : r}));
  } catch (e) {
    SvitloBridge.postMessage(JSON.stringify({k: '$_secret', id: $id, ok: false, data: String(e && e.message || e)}));
  }
})();
''').catchError((Object e) {
      if (!c.isCompleted) c.completeError(e);
    });
    return c.future.timeout(timeout, onTimeout: () {
      _pending.remove(id);
      throw TimeoutException('сайт DTEK не відповідає');
    });
  }

  /// Операції по черзі: WebView один, а сторінки в різних регіонів різні.
  Future<T> _locked<T>(Future<T> Function() fn) {
    final result = _queue.then((_) => fn());
    _queue = result.then((_) {}, onError: (_) {});
    return result;
  }

  Future<void> _open(String url, {bool reload = false}) async {
    if (!supported) throw UnsupportedError('невидимий браузер недоступний');
    if (!allowedUrl(url)) throw ArgumentError('недозволена адреса');
    if (_url == url && _ready && !reload) return;
    _url = url;
    _ready = false;
    await controller.loadRequest(Uri.parse(url));

    // Чекаємо, поки пройде перевірка Incapsula і на сторінці зʼявиться графік.
    final deadline = DateTime.now().add(const Duration(seconds: 40));
    while (DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 800));
      try {
        final ok = await _eval(
          "typeof DisconSchedule !== 'undefined' && !!DisconSchedule.fact && typeof \$ === 'function'",
          timeout: const Duration(seconds: 3),
        );
        if (ok == true) {
          _ready = true;
          return;
        }
      } catch (_) {
        // Сторінка ще вантажиться або перезавантажується.
      }
    }
    throw TimeoutException('сайт DTEK не завантажився');
  }

  /// { "м. Бровари": ["вул. ...", ...], ... }
  Future<Map<String, List<String>>> streets(String url) => _locked(() async {
        await _open(url);
        final raw = await _eval('DisconSchedule.streets || {}');
        return {
          for (final e in (raw as Map).entries)
            '${e.key}': [for (final s in (e.value as List)) '$s'],
        };
      });

  /// Будинки вулиці з чергою і поточним відключенням:
  /// { "12": {"sub_type_reason": ["GPV3.1"], "sub_type": "...", "start_date": "...", "end_date": "..."} }
  Future<Map<String, Map<String, dynamic>>> houses(
    String url,
    String city,
    String street,
  ) =>
      _locked(() async {
        await _open(url);
        final raw = await _eval('''
new Promise((resolve, reject) => {
  \$.post(document.querySelector('meta[name="ajaxUrl"]').content, {
    method: 'getHomeNum',
    data: [
      {name: 'city', value: ${jsonEncode(city)}},
      {name: 'street', value: ${jsonEncode(street)}},
      {name: 'updateFact', value: DisconSchedule.fact.update}
    ]
  }, a => a && a.result ? resolve(a.data || {}) : reject('DTEK не знайшов адресу'), 'JSON')
   .fail(e => reject('HTTP ' + e.status));
})''');
        return {
          for (final e in (raw as Map).entries)
            '${e.key}': Map<String, dynamic>.from(e.value as Map),
        };
      });

  /// Файл із сайту, який не пускає звичайні HTTP-клієнти (Чернігівобленерго
  /// відповідає лише браузерам): відкриваємо сторінку сайту й завантажуємо
  /// файл зсередини неї.
  Future<Uint8List> fetchBytes(String pageUrl, String fileUrl) =>
      _locked(() async {
        if (!supported) throw UnsupportedError('невидимий браузер недоступний');
        if (!allowedUrl(pageUrl) || !allowedUrl(fileUrl)) throw ArgumentError('недозволена адреса');
        _url = pageUrl;
        _ready = false;
        await controller.loadRequest(Uri.parse(pageUrl));
        final deadline = DateTime.now().add(const Duration(seconds: 30));
        while (DateTime.now().isBefore(deadline)) {
          await Future<void>.delayed(const Duration(milliseconds: 700));
          try {
            if (await _eval("document.readyState === 'complete'",
                    timeout: const Duration(seconds: 3)) ==
                true) {
              break;
            }
          } catch (_) {}
        }
        final b64 = await _eval('''
fetch(${jsonEncode(fileUrl)}, {cache: 'no-store'})
  .then(r => { if (!r.ok) throw new Error('HTTP ' + r.status); return r.arrayBuffer(); })
  .then(buf => {
    const a = new Uint8Array(buf); let s = '';
    for (let i = 0; i < a.length; i += 0x8000) s += String.fromCharCode.apply(null, a.subarray(i, i + 0x8000));
    return btoa(s);
  })''', timeout: const Duration(seconds: 40));
        return base64Decode('$b64');
      });

  /// Термінове повідомлення DTEK (спливаюче вікно на сторінці відключень):
  /// «Через аварію… графіки не діють». null — нічого немає.
  Future<String?> attention(String url) => _locked(() async {
        await _open(url);
        final t = await _eval(
            "(document.querySelector('.m-attention__text') || {}).innerText || ''");
        final text = '${t ?? ''}'.replaceAll(RegExp(r'\s+'), ' ').trim();
        return text.isEmpty ? null : text;
      });

  /// Сирі DisconSchedule.fact і DisconSchedule.preset (свіже завантаження).
  Future<Map<String, dynamic>> schedule(String url) => _locked(() async {
        await _open(url, reload: true);
        final raw = await _eval(
            '({fact: DisconSchedule.fact, preset: DisconSchedule.preset})');
        return Map<String, dynamic>.from(raw as Map);
      });
}

/// Тримає невидимий WebView у дереві віджетів: на iOS і Android він має
/// бути «на екрані», щоб сторінка виконувалась. Розмір 1×1, майже прозорий.
class DtekBridgeHost extends StatelessWidget {
  const DtekBridgeHost({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!DtekBridge.supported) return child;
    return Stack(
      textDirection: TextDirection.ltr,
      children: [
        Positioned(
          left: 0,
          top: 0,
          width: 1,
          height: 1,
          child: IgnorePointer(
            child: Opacity(
              opacity: 0.01,
              child: WebViewWidget(controller: DtekBridge.instance.controller),
            ),
          ),
        ),
        Positioned.fill(child: child),
      ],
    );
  }
}
