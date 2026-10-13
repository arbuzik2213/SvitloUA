// ignore_for_file: invalid_use_of_visible_for_testing_member
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:svitlo_ua/address.dart';
import 'package:svitlo_ua/regions.dart';
import 'package:svitlo_ua/screens/address_screen.dart';
import 'package:svitlo_ua/i18n.dart';
import 'package:svitlo_ua/places.dart';
import 'package:svitlo_ua/screens/place_screen.dart';
import 'package:svitlo_ua/screens/places_screen.dart';
import 'package:svitlo_ua/screens/settings_screen.dart';
import 'package:svitlo_ua/screens/stats_screen.dart';
import 'package:svitlo_ua/sources/common.dart';
import 'package:svitlo_ua/theme.dart';

Future<void> loadFont(String family, ByteData data) async {
  await (FontLoader(family)..addFont(Future.value(data))).load();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    HttpOverrides.global = null;
    await loadFont('Unbounded', await rootBundle.load('assets/fonts/Unbounded.ttf'));
    await loadFont('Golos', await rootBundle.load('assets/fonts/GolosText.ttf'));
    final icons = File('${Platform.environment['HOME']}/.pub-cache/hosted/pub.dev/cupertino_icons-1.0.9/assets/CupertinoIcons.ttf');
    await loadFont('packages/cupertino_icons/CupertinoIcons', ByteData.sublistView(icons.readAsBytesSync()));
  });

  void phone(WidgetTester t) {
    t.view.physicalSize = const Size(1179, 2556);
    t.view.devicePixelRatio = 3;
    t.view.padding = const FakeViewPadding(top: 59 * 3, bottom: 34 * 3);
  }

  Future<void> pumpReal(WidgetTester t, Widget w, {int ticks = 40}) async {
    await t.runAsync(() async {
      await t.pumpWidget(w);
      for (var i = 0; i < ticks; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 250));
        await t.pump();
      }
    });
    await t.pump(const Duration(milliseconds: 400));
  }

  Widget app(Widget home) => MaterialApp(
      debugShowCheckedModeBanner: false, theme: buildTheme(Brightness.light), home: home);

  testWidgets('oblasts', (t) async {
    phone(t);
    await pumpReal(t, app(const OblastScreen()), ticks: 2);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/oblasts.png'));
  });

  testWidgets('queue pick kharkiv', (t) async {
    phone(t);
    await pumpReal(t, app(QueuePickScreen(oblast: oblastById('kharkiv')!)), ticks: 2);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/queue_kharkiv.png'));
  });

  testWidgets('menu', (t) async {
    phone(t);
    final zh = SavedAddress(oblastId: 'zhytomyr', path: const [
      AddressOption('7', 'Житомирський'),
      AddressOption('16657', 'місто Житомир'),
      AddressOption('173934', 'вул. Київська'),
      AddressOption('59', '59', {'queue': 'GPV1.2'}),
    ], queue: 'GPV1.2');
    SharedPreferences.setMockInitialValues({
      'places_v1': jsonEncode([
        Place(id: 'a', name: 'Дім', oblastId: 'kyiv',
            address: const SavedAddress(oblastId: 'kyiv', path: [], queue: 'GPV20.1')).toJson(),
        Place(id: 'b', name: 'Батьки', oblastId: 'zhytomyr', address: zh).toJson(),
        Place(id: 'c', name: 'Дача', oblastId: 'vinnytsia').toJson(),
      ]),
    });
    await t.runAsync(() async {
      await Settings.instance.load();
      await PlaceStore.instance.load();
    });
    await pumpReal(t, app(const PlacesScreen()));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/menu.png'));
  });

  testWidgets('settings', (t) async {
    phone(t);
    SharedPreferences.setMockInitialValues({'remind': true, 'remind_lead': 30});
    await t.runAsync(() => Settings.instance.load());
    await pumpReal(t, app(const SettingsScreen()), ticks: 2);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/settings.png'));
  });

  testWidgets('kirovohrad news', (t) async {
    phone(t);
    SharedPreferences.setMockInitialValues({
      'places_v1': jsonEncode([
        Place(id: 'k', name: 'Бабуся', oblastId: 'kirovohrad',
            address: const SavedAddress(oblastId: 'kirovohrad', path: [], queue: 'GPV3.1')).toJson(),
      ]),
    });
    await t.runAsync(() => PlaceStore.instance.load());
    await pumpReal(t, app(const PlaceScreen(placeId: 'k')));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/kirovohrad.png'));
  });

  testWidgets('themes', (t) async {
    phone(t);
    SharedPreferences.setMockInitialValues({'accent': 'green', 'app_icon': 'green'});
    await t.runAsync(() => Settings.instance.load());
    await pumpReal(
        t,
        MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: buildTheme(Brightness.light, accent: Settings.instance.accent),
            home: const SettingsScreen()),
        ticks: 3);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/settings_green.png'));
  });

  testWidgets('menu black blue', (t) async {
    phone(t);
    final zh = SavedAddress(oblastId: 'zhytomyr', path: const [
      AddressOption('7', 'Житомирський'),
      AddressOption('16657', 'місто Житомир'),
      AddressOption('173934', 'вул. Київська'),
      AddressOption('59', '59', {'queue': 'GPV1.2'}),
    ], queue: 'GPV1.2');
    SharedPreferences.setMockInitialValues({
      'places_v1': jsonEncode([
        Place(id: 'a', name: 'Дім', oblastId: 'kyiv',
            address: const SavedAddress(oblastId: 'kyiv', path: [], queue: 'GPV20.1')).toJson(),
        Place(id: 'b', name: 'Батьки', oblastId: 'zhytomyr', address: zh).toJson(),
      ]),
    });
    await t.runAsync(() => PlaceStore.instance.load());
    await pumpReal(
        t,
        MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: buildTheme(Brightness.dark, accent: Accent.blue, black: true),
            home: const PlacesScreen()));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/menu_black_blue.png'));
  });

  testWidgets('english', (t) async {
    phone(t);
    final zh = SavedAddress(oblastId: 'zhytomyr', path: const [
      AddressOption('7', 'Житомирський'),
      AddressOption('16657', 'місто Житомир'),
      AddressOption('173934', 'вул. Київська'),
      AddressOption('59', '59', {'queue': 'GPV1.2'}),
    ], queue: 'GPV1.2');
    SharedPreferences.setMockInitialValues({
      'lang': 'en',
      'places_v1': jsonEncode([
        Place(id: 'a', name: 'Home', oblastId: 'kyiv',
            address: const SavedAddress(oblastId: 'kyiv', path: [], queue: 'GPV20.1')).toJson(),
        Place(id: 'b', name: 'Parents', oblastId: 'zhytomyr', address: zh).toJson(),
        Place(id: 'c', name: 'Grandma', oblastId: 'kirovohrad',
            address: const SavedAddress(oblastId: 'kirovohrad', path: [], queue: 'GPV3.1')).toJson(),
      ]),
    });
    await t.runAsync(() async {
      await Settings.instance.load();
      await PlaceStore.instance.load();
    });
    await pumpReal(t, app(const PlacesScreen()));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/en_menu.png'));
  });

  testWidgets('english place', (t) async {
    phone(t);
    await pumpReal(t, app(const PlaceScreen(placeId: 'b')));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/en_place.png'));
    chosenLang = AppLang.uk;
  });

  testWidgets('stats', (t) async {
    phone(t);
    chosenLang = AppLang.uk;
    final today = kyivToday();
    final hours = [4, 7, 0, 6, 8, 3.5, 5, 6, 0, 2, 7.5, 9, 4, 3];
    SharedPreferences.setMockInitialValues({
      'stats_v1': jsonEncode({
        'a': {
          for (var i = 0; i < hours.length; i++)
            '${today - (hours.length - 1 - i) * 86400}': (hours[i] * 3600).round(),
        },
      }),
    });
    const place = Place(id: 'a', name: 'Дім', oblastId: 'kyiv',
        address: SavedAddress(oblastId: 'kyiv', path: [], queue: 'GPV20.1'));
    await pumpReal(t, app(const StatsScreen(place: place)), ticks: 4);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/stats.png'));
  });
}
