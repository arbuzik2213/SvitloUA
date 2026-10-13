// ignore_for_file: avoid_print
import 'package:flutter_test/flutter_test.dart';
import 'package:svitlo_ua/address.dart';
import 'package:svitlo_ua/sources/regional.dart';

void main() {
  test('kirovohrad: громада → місто → вулиця → будинок → черга', () async {
    final p = regionalProvider('kirovohrad')!;
    final src = p.address!;
    final otg = (await src.options(0, [], 'Кропивницька')).first;
    final city = (await src.options(1, [otg], 'Кропивницький')).first;
    final street = (await src.options(2, [otg, city], 'Павлоградська')).first;
    final houses = await src.options(3, [otg, city, street], '');
    print('${otg.label} / ${city.label} / ${street.label}: ${houses.length} будинків');
    final path = [otg, city, street, houses.first];
    final q = await src.queue(path);
    print('ЧЕРГА: $q');
    final s = await p.schedule(SavedAddress(oblastId: 'kirovohrad', path: path, queue: q!));
    print('ГРАФІК: днів=${s.days.length} черг=${s.queueNames.length}');
  }, timeout: const Timeout(Duration(minutes: 2)));
}
