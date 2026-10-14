import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'background.dart';
import 'i18n.dart';
import 'emergency.dart';
import 'places.dart';
import 'screens/places_screen.dart';
import 'sources/dtek_bridge.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Future.wait([
    Settings.instance.load(),
    PlaceStore.instance.load(),
    EmergencyDismissals.instance.load(),
  ]);
  // Не чекаємо: реєстрація фонового завдання не повинна затримувати запуск.
  setupBackgroundRefresh();
  runApp(const SvitloApp());
}

class SvitloApp extends StatelessWidget {
  const SvitloApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Settings.instance,
      builder: (context, _) => MaterialApp(
        title: 'Є Світло',
        debugShowCheckedModeBanner: false,
        locale: chosenLang == null ? null : Locale(chosenLang!.name),
        supportedLocales: [for (final l in AppLang.values) Locale(l.name)],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        theme: buildTheme(Brightness.light, accent: Settings.instance.accent),
        darkTheme: buildTheme(Brightness.dark,
            accent: Settings.instance.accent,
            black: Settings.instance.theme == ThemeModeSetting.black),
        themeMode: switch (Settings.instance.theme) {
          ThemeModeSetting.system => ThemeMode.system,
          ThemeModeSetting.light => ThemeMode.light,
          ThemeModeSetting.dark || ThemeModeSetting.black => ThemeMode.dark,
        },
        builder: (context, child) {
          // Прозорий статус-бар з іконками під колір теми (на iPhone теж).
          final dark = Theme.of(context).brightness == Brightness.dark;
          return AnnotatedRegion<SystemUiOverlayStyle>(
            value:
                (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
                    .copyWith(
              statusBarColor: Colors.transparent,
              systemNavigationBarColor: context.palette.paper,
            ),
            child: DtekBridgeHost(child: child!),
          );
        },
        home: const PlacesScreen(),
      ),
    );
  }
}
