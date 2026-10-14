// ignore_for_file: avoid_print, invalid_use_of_visible_for_testing_member
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:svitlo_ua/address.dart';
import 'package:svitlo_ua/regions.dart';
import 'package:svitlo_ua/sources/schedule_service.dart';

void main() {
  SharedPreferences.setMockInitialValues({});
  test('Київ зараз: екстрені?', () async {
    final kyiv = oblasts.firstWhere((o) => o.id == 'kyiv');
    final r = await ScheduleService()
        .load(kyiv, const SavedAddress(oblastId: 'kyiv', path: [], queue: 'GPV20.1'));
    print('днів=${r.schedule.days.length} ЕКСТРЕНІ: ${r.emergency}');
  });
}
