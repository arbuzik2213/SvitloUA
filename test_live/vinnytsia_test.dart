// ignore_for_file: avoid_print
import 'package:flutter_test/flutter_test.dart';
import 'package:svitlo_ua/address.dart';
import 'package:svitlo_ua/sources/regional.dart';

void main() {
  test('vinnytsia: адреса → черга → графік', () async {
    final p = regionalProvider('vinnytsia')!;
    final src = p.address!;
    final cities = await src.options(0, [], 'Вінниця');
    final city = cities.firstWhere((c) => c.label.startsWith('м.Вінниця'));
    final streets = await src.options(1, [city], 'Соборна');
    final houses = await src.options(2, [city, streets.first], '');
    print('міст ${cities.length}, вулиць ${streets.length}, будинків ${houses.length}: ${houses.take(8).map((h) => h.label)}');
    final path = [city, streets.first, houses.first];
    final q = await src.queue(path);
    print('ЧЕРГА: $q');
    final s = await p.schedule(SavedAddress(oblastId: 'vinnytsia', path: path, queue: q!));
    print('ГРАФІК: днів=${s.days.length} черг=${s.queueNames}');
    print('ПОВІДОМЛЕННЯ: ${await p.notice(SavedAddress(oblastId: 'vinnytsia', path: path, queue: q))}');
  }, timeout: const Timeout(Duration(minutes: 2)));
}
