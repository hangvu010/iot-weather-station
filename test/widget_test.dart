import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:weather_nowcasting/main.dart';
import 'package:weather_nowcasting/reading.dart';

void main() {
  testWidgets('shows station title and sensor values', (tester) async {
    const reading = StationReading(
      temperature: 26,
      humidity: 60,
      darkness: 20,
      water: 0,
      pressure: 1010.5,
      pressureDelta: -0.3,
      temperatureError: false,
      humidityError: false,
      lightError: false,
      waterError: false,
      pressureError: false,
      status: StationStatus.sunny,
      title: 'TRỜI NẮNG RÁO',
      message: 'Thời tiết thuận lợi.',
      alertRank: 0,
      sunAlert: false,
      sunTitle: null,
      sunMessage: null,
      sampledAt: null,
    );

    await tester.binding.setSurfaceSize(const Size(400, 2000));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StationView(
            reading: reading,
            error: null,
            online: true,
            alertsOn: true,
            onAlerts: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('TRỜI NẮNG RÁO'), findsOneWidget);
    expect(find.text('26'), findsOneWidget);
    expect(find.text('60%'), findsOneWidget);
    expect(find.text('80%'), findsOneWidget);
    expect(find.text('0 mm'), findsOneWidget);
    expect(find.text('1011 hPa'), findsOneWidget);
    expect(find.text('Ổn định'), findsOneWidget);
    expect(find.text('Gợi ý thời tiết'), findsOneWidget);
    expect(find.text('Áp suất 2 giờ gần đây'), findsOneWidget);
    expect(find.text('Lịch sử cảnh báo'), findsOneWidget);
    expect(find.text('Trực tiếp'), findsOneWidget);
  });
}
