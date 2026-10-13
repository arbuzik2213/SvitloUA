// ignore_for_file: avoid_print, invalid_use_of_visible_for_testing_member
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:svitlo_ua/address.dart';
import 'package:svitlo_ua/models.dart';
import 'package:svitlo_ua/regions.dart';
import 'package:svitlo_ua/sources/address_source.dart';
import 'package:svitlo_ua/sources/schedule_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() {
    HttpOverrides.global = null;
    SharedPreferences.setMockInitialValues({});
  });

  test('Київ лише за чергою', () async {
    final o = oblastById('kyiv')!;
    for (final q in ['GPV20.1', 'GPV3.1']) {
      final r = await ScheduleService().load(o, SavedAddress(oblastId: 'kyiv', path: const [], queue: q));
      final s = r.schedule;
      final off = s.intervalsFor(q).where((i) => i.power == Power.off);
      print('$q: ${s.source}, днів ${s.days.length}: ${off.map((i) => '${kyivDate(i.start)} ${kyivTime(i.start)}-${kyivTime(i.end)}').join('; ')}');
      expect(s.queueNames.containsKey(q), isTrue);
    }
  });

  test('розумний пошук вулиць Києва', () async {
    final src = YasnoAddressSource(oblastById('kyiv')!);
    for (final q in ['вул Хрещатик', 'Лесі Українки', 'Леси Украинки', 'проспект Бандери', 'хрещатик', 'просп. Берестейський']) {
      final r = await src.options(0, const [], q);
      print('«$q» → ${r.take(3).map((o) => o.label).join(', ')}');
      expect(r, isNotEmpty);
    }
  });
}
