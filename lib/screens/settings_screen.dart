import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_icon.dart';
import '../places.dart';
import '../reminders.dart';
import '../theme.dart';
import '../widget_data.dart';
import '../widgets/pressable.dart';
import '../i18n.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  static const version = '1.8.0';

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = Settings.instance;

    Widget section(String title, List<Widget> children) => Padding(
          padding: const EdgeInsets.only(top: 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title.toUpperCase(), style: label(p.muted)),
              const SizedBox(height: 10),
              Container(
                decoration: BoxDecoration(
                  color: p.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: p.line),
                ),
                child: Column(children: [
                  for (var i = 0; i < children.length; i++) ...[
                    if (i > 0) Divider(height: 1, indent: 16, color: p.line),
                    children[i],
                  ],
                ]),
              ),
            ],
          ),
        );

    Widget row(String title,
            {String? subtitle, Widget? trailing, VoidCallback? onTap}) =>
        Pressable(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: body(16, weight: FontWeight.w500, color: p.ink)),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(subtitle, style: body(13, color: p.muted)),
                    ],
                  ],
                ),
              ),
              if (trailing != null) trailing,
            ]),
          ),
        );

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListenableBuilder(
          listenable: s,
          builder: (context, _) => ListView(
            physics: const BouncingScrollPhysics(
                parent: AlwaysScrollableScrollPhysics()),
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 48),
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Pressable(
                  onTap: () => Navigator.pop(context),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(0, 8, 16, 8),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(CupertinoIcons.back, color: p.ink, size: 22),
                      SizedBox(width: 2),
                      Text(tr('Графіки'), style: body(16, color: p.ink)),
                    ]),
                  ),
                ),
              ),
              SizedBox(height: 12),
              Text(tr('Налаштування'), style: display(30, color: p.ink)),
              section(tr('Вигляд'), [
                Padding(
                  padding: EdgeInsets.all(12),
                  child: SizedBox(
                    width: double.infinity,
                    child: CupertinoSlidingSegmentedControl<ThemeModeSetting>(
                      groupValue: s.theme,
                      backgroundColor: p.line.withValues(alpha: 0.6),
                      thumbColor: p.paper,
                      children: {
                        for (final (m, t) in [
                          (ThemeModeSetting.system, tr('Авто')),
                          (ThemeModeSetting.light, tr('Світла')),
                          (ThemeModeSetting.dark, tr('Темна')),
                          (ThemeModeSetting.black, tr('Чорна')),
                        ])
                          m: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Text(t,
                                style: body(14,
                                    weight: FontWeight.w500, color: p.ink)),
                          ),
                      },
                      onValueChanged: (v) {
                        if (v != null) s.setTheme(v);
                      },
                    ),
                  ),
                ),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(tr('Колір'), style: body(14, color: p.muted)),
                      const SizedBox(height: 12),
                      Wrap(spacing: 12, runSpacing: 12, children: [
                        for (final a in Accent.values)
                          Pressable(
                            onTap: () => s.setAccent(a),
                            child: Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: Theme.of(context).brightness ==
                                        Brightness.dark
                                    ? a.night
                                    : a.day,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: s.accent == a
                                      ? p.ink
                                      : Colors.transparent,
                                  width: 3,
                                ),
                              ),
                              child: s.accent == a
                                  ? Icon(CupertinoIcons.checkmark,
                                      size: 18, color: p.onLight)
                                  : null,
                            ),
                          ),
                      ]),
                    ],
                  ),
                ),
                if (appIconSupported)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(tr('Іконка застосунку'),
                            style: body(14, color: p.muted)),
                        const SizedBox(height: 12),
                        LayoutBuilder(builder: (context, c) {
                          const cols = 4, gap = 12.0;
                          final w = (c.maxWidth - gap * (cols - 1)) / cols;
                          return Wrap(spacing: gap, runSpacing: gap, children: [
                            for (final (key, name) in appIcons)
                              Pressable(
                                onTap: () async {
                                  if (await changeAppIcon(key)) {
                                    await s.setAppIcon(key);
                                  }
                                },
                                child: SizedBox(
                                  width: w,
                                  child: Column(children: [
                                    Container(
                                      padding: const EdgeInsets.all(3),
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(18),
                                        border: Border.all(
                                          color: s.appIcon == key
                                              ? p.ink
                                              : Colors.transparent,
                                          width: 2.5,
                                        ),
                                      ),
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(14),
                                        child: Image.asset(
                                            'assets/icon/variants/$key.png'),
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(name,
                                          maxLines: 1,
                                          style: body(11.5, color: p.muted)),
                                    ),
                                  ]),
                                ),
                              ),
                          ]);
                        }),
                        if (defaultTargetPlatform ==
                            TargetPlatform.android) ...[
                          const SizedBox(height: 10),
                          Text(
                            tr('На Android нова іконка зʼявиться після закриття застосунку.'),
                            style: body(12.5, color: p.muted),
                          ),
                        ],
                      ],
                    ),
                  ),
              ]),
              if (WidgetData.supported)
                section(tr('Віджет'), [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                    child: SizedBox(
                      width: double.infinity,
                      child: CupertinoSlidingSegmentedControl<WidgetStyle>(
                        groupValue: s.widgetStyle,
                        backgroundColor: p.line.withValues(alpha: 0.6),
                        thumbColor: p.paper,
                        children: {
                          for (final (w, t) in [
                            (WidgetStyle.solid, tr('Як тема')),
                            (WidgetStyle.glass, tr('Прозорий')),
                            (WidgetStyle.color, tr('Кольоровий')),
                          ])
                            w: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Text(t, style: body(14, weight: FontWeight.w500, color: p.ink)),
                            ),
                        },
                        onValueChanged: (v) {
                          if (v != null) s.setWidgetStyle(v);
                        },
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
                    child: Text(
                      tr('Віджет бере тему й колір застосунку. Додайте його на головний екран: утримуйте палець на порожньому місці → Віджети → Є Світло. Є три розміри.'),
                      style: body(12.5, color: p.muted, height: 1.4),
                    ),
                  ),
                ]),
              section(tr('Мова'), [
                for (final (l, name) in [
                  (null, tr('Як у системі')),
                  for (final l in AppLang.values) (l, l.nativeName),
                ])
                  row(
                    name,
                    onTap: () => s.setLang(l),
                    trailing: s.lang == l
                        ? Icon(CupertinoIcons.checkmark, size: 18, color: p.ink)
                        : null,
                  ),
              ]),
              section(tr('Нагадування'), [
                row(
                  tr('Повідомляти про екстрені відключення'),
                  subtitle: tr('Коли графіки скасовують через аварію чи дефіцит'),
                  trailing: CupertinoSwitch(
                    value: s.emergencyAlerts,
                    activeTrackColor: p.light,
                    onChanged: (v) async {
                      if (v) await Reminders.instance.requestPermission();
                      await s.setEmergencyAlerts(v);
                    },
                  ),
                ),
                row(
                  tr('Нагадувати перед відключенням'),
                  subtitle:
                      tr('Сповіщення на телефоні за графіком усіх ваших місць'),
                  trailing: CupertinoSwitch(
                    value: s.remind,
                    activeTrackColor: p.light,
                    onChanged: (v) async {
                      if (v && !await Reminders.instance.requestPermission()) {
                        if (!context.mounted) return;
                        showCupertinoDialog<void>(
                          context: context,
                          builder: (c) => CupertinoAlertDialog(
                            title: Text(tr('Сповіщення вимкнені')),
                            content: Text(
                                tr('Дозвольте сповіщення для «Є Світло» в налаштуваннях телефону.')),
                            actions: [
                              CupertinoDialogAction(
                                  child: Text('OK'),
                                  onPressed: () => Navigator.pop(c)),
                            ],
                          ),
                        );
                        return;
                      }
                      await s.setRemind(v);
                    },
                  ),
                ),
                if (s.remind) ...[
                  Container(
                    width: double.infinity,
                    padding: EdgeInsets.fromLTRB(16, 12, 16, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(tr('Коли нагадати (можна кілька)'),
                            style: body(14, color: p.muted)),
                        SizedBox(height: 10),
                        Wrap(spacing: 8, runSpacing: 8, children: [
                          for (final (m, t) in [
                            (60, tr('За 1 год')),
                            (30, tr('За 30 хв')),
                            (10, tr('За 10 хв')),
                            (0, tr('Коли вимкнуть')),
                          ])
                            Pressable(
                              onTap: () => s.toggleLead(m),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 14, vertical: 10),
                                decoration: BoxDecoration(
                                  color: s.leads.contains(m)
                                      ? p.ink
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                      color:
                                          s.leads.contains(m) ? p.ink : p.line),
                                ),
                                child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (s.leads.contains(m)) ...[
                                        Icon(CupertinoIcons.checkmark,
                                            size: 14, color: p.paper),
                                        const SizedBox(width: 6),
                                      ],
                                      Text(t,
                                          style: body(14.5,
                                              weight: FontWeight.w500,
                                              color: s.leads.contains(m)
                                                  ? p.paper
                                                  : p.ink)),
                                    ]),
                              ),
                            ),
                        ]),
                      ],
                    ),
                  ),
                  row(
                    tr('Коли світло повернуть'),
                    subtitle: tr('Сповіщення в час увімкнення за графіком'),
                    trailing: CupertinoSwitch(
                      value: s.remindBack,
                      activeTrackColor: p.light,
                      onChanged: s.setRemindBack,
                    ),
                  ),
                  row(
                    tr('Показати приклад'),
                    subtitle: tr('Так виглядатиме нагадування'),
                    trailing: Icon(CupertinoIcons.bell, size: 18, color: p.muted),
                    onTap: Reminders.instance.showSample,
                  ),
                ],
              ]),
              section(tr('Графік'), [
                row(
                  tr('Показувати завтра'),
                  subtitle:
                      tr('Графік на наступний день, коли обленерго його опублікує'),
                  trailing: CupertinoSwitch(
                    value: s.showTomorrow,
                    activeTrackColor: p.light,
                    onChanged: s.setShowTomorrow,
                  ),
                ),
              ]),
              section(tr('Дані'), [
                row(
                  tr('Очистити збережені графіки'),
                  subtitle: tr('Кеш для роботи без мережі. Ваші місця залишаться.'),
                  onTap: () async {
                    final n = await s.clearCache();
                    if (!context.mounted) return;
                    showCupertinoDialog<void>(
                      context: context,
                      builder: (c) => CupertinoAlertDialog(
                        title: Text(tr('Готово')),
                        content: Text(tr('Видалено збережених графіків: {0}', [n])),
                        actions: [
                          CupertinoDialogAction(
                              child: const Text('OK'),
                              onPressed: () => Navigator.pop(c)),
                        ],
                      ),
                    );
                  },
                ),
              ]),
              section(tr('Про застосунок'), [
                row(tr('Версія'),
                    trailing: Text(version, style: body(15, color: p.muted))),
                row(
                  tr('Звідки графіки'),
                  subtitle:
                      tr('Yasno, сайти DTEK і обласних обленерго. Застосунок неофіційний: графік може змінитися — у сумнівах перевіряйте сайт обленерго.'),
                ),
                row(
                  tr('Код на GitHub'),
                  trailing: Icon(CupertinoIcons.arrow_up_right,
                      size: 16, color: p.muted),
                  onTap: () => launchUrl(
                    Uri.parse('https://github.com/arbuzik2213/SvitloUA'),
                    mode: LaunchMode.externalApplication,
                  ),
                ),
              ]),
            ],
          ),
        ),
      ),
    );
  }
}
