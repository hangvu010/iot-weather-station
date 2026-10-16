import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:weather_nowcasting/station_log.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('marks pre_rain as verified after rain', () async {
    final log = StationLog();
    await log.addAlert(kind: 'pre_rain', label: 'Sắp mưa');
    await log.addAlert(kind: 'raining', label: 'Có mưa');
    await log.markRainVerified();
    expect(log.alerts.any((e) => e.kind == 'pre_rain' && e.verified == true), isTrue);
  });

  test('stores pressure samples with gap', () async {
    final log = StationLog();
    await log.notePressure(1010, ok: true);
    await log.notePressure(1009.5, ok: true);
    expect(log.pressure.length, 1);
  });
}
