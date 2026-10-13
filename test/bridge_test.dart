import 'package:flutter_test/flutter_test.dart';
import 'package:svitlo_ua/sources/dtek_bridge.dart';

void main() {
  test('невидимий браузер ходить лише на сайти DTEK і Чернігівобленерго', () {
    expect(DtekBridge.allowedUrl('https://www.dtek-kem.com.ua/ua/shutdowns'), isTrue);
    expect(DtekBridge.allowedUrl('https://chernihivoblenergo.com.ua/blackouts'), isTrue);
    expect(DtekBridge.allowedUrl('http://www.dtek-kem.com.ua/'), isFalse);
    expect(DtekBridge.allowedUrl('https://dtek-kem.com.ua.evil.com/'), isFalse);
    expect(DtekBridge.allowedUrl('https://evil.com/?u=dtek-kem.com.ua'), isFalse);
    expect(DtekBridge.allowedUrl('intent://x#Intent;end'), isFalse);
  });
}
