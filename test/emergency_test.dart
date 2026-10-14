import 'package:flutter_test/flutter_test.dart';
import 'package:svitlo_ua/sources/schedule_service.dart';
import 'package:svitlo_ua/sources/yasno.dart';

void main() {
  test('Yasno: EmergencyShutdowns — екстрені, порожні слоти не стають «світло є»', () {
    final raw = {
      '20.1': {
        'today': {'slots': [], 'date': '2026-10-14T00:00:00+03:00', 'status': 'EmergencyShutdowns'},
        'tomorrow': {'slots': [], 'date': '2026-10-15T00:00:00+03:00', 'status': 'EmergencyShutdowns'},
        'updatedOn': '2026-10-14T11:10:24+00:00',
      },
    };
    expect(yasnoEmergency(raw, 'GPV20.1'), isTrue);
    expect(yasnoEmergency(raw, 'GPV3.1'), isFalse);
    expect(parseYasnoSchedule(raw).days, isEmpty);
  });

  test('тексти про екстрені відключення', () {
    expect(mentionsEmergency('Через аварію в мережі знеструмлено частину правого берега. Стабілізаційні графіки в Києві не діють.'), isTrue);
    expect(mentionsEmergency('У Вінницькій області застосовано екстрені відключення'), isTrue);
    expect(mentionsEmergency('Застосовуються графіки аварійних відключень (ГАВ)'), isTrue);
    expect(mentionsEmergency('Завтра графіки погодинних відключень застосовуватися не будуть'), isFalse);
    expect(mentionsEmergency('Графік на 15 жовтня: 1.1 08:00-10:00'), isFalse);
  });
}
