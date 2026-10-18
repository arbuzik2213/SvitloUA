// Скриншоти для Google Play на прикладних даних (без мережі).
// flutter test test_live/store_shots_test.dart --update-goldens
// ignore_for_file: invalid_use_of_visible_for_testing_member
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:svitlo_ua/address.dart';
import 'package:svitlo_ua/i18n.dart';
import 'package:svitlo_ua/models.dart';
import 'package:svitlo_ua/places.dart';
import 'package:svitlo_ua/screens/place_screen.dart';
import 'package:svitlo_ua/screens/places_screen.dart';
import 'package:svitlo_ua/screens/settings_screen.dart';
import 'package:svitlo_ua/screens/stats_screen.dart';
import 'package:svitlo_ua/sources/common.dart';
import 'package:svitlo_ua/sources/schedule_service.dart';
import 'package:svitlo_ua/theme.dart';

Future<void> loadFont(String family, ByteData data) async {
  await (FontLoader(family)..addFont(Future.value(data))).load();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  chosenLang = AppLang.uk;

  // Прикладні графіки відносно «зараз»: Дім — світла немає, решта — є.
  final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
  final today = kyivToday(now);
  final nowMin = (now - today) ~/ 60;
  int r30(int m) => (m ~/ 30) * 30;
  Span sp(int from, int to) => Span(from.clamp(0, 1440), to.clamp(0, 1440));

  RegionSchedule sched(String q, List<Span> todaySpans, List<Span> tomorrow) => scheduleFromSpans({
        today: {q: todaySpans},
        today + 86400: {q: tomorrow},
      }, source: 'Yasno', updated: '${kyivTime(now - 1200)}');

  final home = sched('GPV3.1', [
    sp(r30(nowMin) - 300, r30(nowMin) - 120),
    sp(r30(nowMin) - 60, r30(nowMin) + 90),
    sp(r30(nowMin) + 330, r30(nowMin) + 480),
  ], [const Span(480, 720), const Span(1080, 1260)]);
  final work = sched('GPV2.1', [
    sp(r30(nowMin) - 420, r30(nowMin) - 240),
    sp(r30(nowMin) + 150, r30(nowMin) + 300),
  ], [const Span(600, 780), const Span(1200, 1380)]);
  final parents = sched('GPV5.1', [
    sp(r30(nowMin) + 240, r30(nowMin) + 420),
  ], [const Span(360, 540)]);

  const addrHome = SavedAddress(oblastId: 'kyiv', path: [
    AddressOption('1', 'вул. Хрещатик'),
    AddressOption('2', '22', {'queue': 'GPV3.1'}),
  ], queue: 'GPV3.1');
  const addrWork = SavedAddress(oblastId: 'lviv', path: [
    AddressOption('1', 'м. Львів'),
    AddressOption('2', 'просп. Свободи'),
    AddressOption('3', '15', {'queue': 'GPV2.1'}),
  ], queue: 'GPV2.1');
  const addrParents = SavedAddress(oblastId: 'kirovohrad', path: [
    AddressOption('1', 'Кропивницька'),
    AddressOption('2', 'Кропивницький'),
    AddressOption('3', 'вул. Павлоградська'),
    AddressOption('4', '1', {'queue': 'GPV5.1'}),
  ], queue: 'GPV5.1');

  setUpAll(() async {
    HttpOverrides.global = null;
    await loadFont('Unbounded', await rootBundle.load('assets/fonts/Unbounded.ttf'));
    await loadFont('Golos', await rootBundle.load('assets/fonts/GolosText.ttf'));
    final icons = File('${Platform.environment['HOME']}/.pub-cache/hosted/pub.dev/cupertino_icons-1.0.9/assets/CupertinoIcons.ttf');
    await loadFont('packages/cupertino_icons/CupertinoIcons', ByteData.sublistView(icons.readAsBytesSync()));
    ScheduleService.debugLoad = (o, a) async => LoadResult(switch (a?.queue) {
          'GPV2.1' => work,
          'GPV5.1' => parents,
          _ => home,
        });
  });

  Future<void> seed() async {
    SharedPreferences.setMockInitialValues({
      'places_v1': jsonEncode([
        const Place(id: 'a', name: 'Дім', oblastId: 'kyiv', address: addrHome).toJson(),
        const Place(id: 'b', name: 'Робота', oblastId: 'lviv', address: addrWork).toJson(),
        const Place(id: 'c', name: 'Батьки', oblastId: 'kirovohrad', address: addrParents).toJson(),
      ]),
      'remind': true,
      'remind_back': true,
      'asked_notifications': true,
      'lang': 'uk',
    });
  }

  void phone(WidgetTester t) {
    t.view.physicalSize = const Size(1179, 2556);
    t.view.devicePixelRatio = 3;
    t.view.padding = const FakeViewPadding(top: 59 * 3, bottom: 34 * 3);
  }

  Future<void> pump(WidgetTester t, Widget w, {Brightness b = Brightness.light, Accent accent = Accent.yellow}) async {
    await t.runAsync(() async {
      await Settings.instance.load();
      await PlaceStore.instance.load();
      await t.pumpWidget(MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildTheme(b, accent: accent, black: b == Brightness.dark),
          home: w));
      for (var i = 0; i < 12; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 150));
        await t.pump();
      }
    });
    await t.pump(const Duration(milliseconds: 400));
  }

  testWidgets('5 stats', (t) async {
    phone(t);
    final hours = [4, 7, 0, 6, 8, 3.5, 5, 6, 0, 2, 7.5, 9, 4, 3];
    SharedPreferences.setMockInitialValues({
      'lang': 'uk',
      'stats_v1': jsonEncode({
        'a': {
          for (var i = 0; i < hours.length; i++)
            '${today - (hours.length - 1 - i) * 86400}': (hours[i] * 3600).round(),
        },
      }),
    });
    await pump(t, const StatsScreen(place: Place(id: 'a', name: 'Дім', oblastId: 'kyiv', address: addrHome)));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('../store/raw/5_stats.png'));
  });

  testWidgets('1 menu', (t) async {
    phone(t);
    await seed();
    await pump(t, const PlacesScreen());
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('../store/raw/1_menu.png'));
  });

  testWidgets('2 place', (t) async {
    phone(t);
    await seed();
    await pump(t, const PlaceScreen(placeId: 'b'));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('../store/raw/2_place.png'));
  });

  testWidgets('3 place dark', (t) async {
    phone(t);
    await seed();
    await pump(t, const PlaceScreen(placeId: 'a'), b: Brightness.dark);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('../store/raw/3_place_dark.png'));
  });

  testWidgets('4 settings', (t) async {
    phone(t);
    await seed();
    await pump(t, const SettingsScreen(), accent: Accent.green);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('../store/raw/4_settings.png'));
  });

}
