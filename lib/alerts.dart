import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:weather_nowcasting/reading.dart';
import 'package:weather_nowcasting/station_log.dart';

class StationAlerts {
  StationAlerts({StationLog? log}) : log = log ?? StationLog();

  static const _prefKey = 'alerts_enabled';
  final StationLog log;
  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  bool ready = false;
  int? _lastRank;
  bool _sunLatched = false;
  bool _pressureLatched = false;
  bool _wasDry = true;
  StationStatus? _lastStatus;

  Future<bool> loadEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_prefKey) ?? true;
  }

  Future<void> saveEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefKey, value);
  }

  Future<void> init() async {
    if (ready) return;
    try {
      final ok = await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@drawable/ic_stat_weather'),
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
          windows: WindowsInitializationSettings(
            appName: 'Trạm thời tiết',
            appUserModelId: 'FPT.TramThoiTiet',
            guid: '7c3e1a20-9b4d-4f6a-8c21-5d0e6a1b2c3d',
          ),
        ),
      );
      ready = ok != false;
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await android?.requestNotificationsPermission();
    } catch (error) {
      ready = false;
      debugPrint('Không khởi tạo được thông báo: $error');
    }
  }

  Future<({String title, String body})?> onReading(
    StationReading reading, {
    required bool enabled,
  }) async {
    final rank = reading.alertRank;
    _lastRank = rank;
    ({String title, String body})? popup;
    final wet = !reading.waterError && reading.water > 1;
    final flood = reading.status == StationStatus.flood ||
        (!reading.waterError && reading.water >= 25);

    if (enabled && flood && _lastStatus != StationStatus.flood) {
      popup = reading.status == StationStatus.flood
          ? (title: reading.title, body: reading.message)
          : (
              title: 'CẢNH BÁO NGẬP LỤT!',
              body: 'Mực nước đo được đạt mức nguy hiểm.',
            );
      await log.addAlert(kind: 'flood', label: 'Ngập');
    } else if (enabled && wet && _wasDry) {
      popup = reading.status == StationStatus.raining
          ? (title: reading.title, body: reading.message)
          : (
              title: 'TRỜI ĐANG CÓ MƯA',
              body: 'Que đo đã chạm nước. Hãy mang theo áo mưa khi ra ngoài.',
            );
      await log.addAlert(kind: 'raining', label: 'Có mưa');
      await log.markRainVerified();
    } else if (enabled &&
        !wet &&
        reading.status == StationStatus.preRain &&
        _lastStatus != StationStatus.preRain) {
      popup = (title: reading.title, body: reading.message);
      await log.addAlert(kind: 'pre_rain', label: 'Sắp mưa');
    }

    if (popup != null) {
      await _show(
        DateTime.now().millisecondsSinceEpoch % 100000 + 8000,
        popup.title,
        popup.body,
      );
    }
    _wasDry = !wet;
    _lastStatus = reading.status;

    if (reading.sunAlert && !_sunLatched) {
      final sunTitle = reading.sunTitle ?? 'TRỜI QUÁ NẮNG';
      final sunBody = reading.sunMessage ?? 'Hạn chế ra nắng gắt.';
      popup ??= (title: sunTitle, body: sunBody);
      if (enabled) {
        await _show(7403, sunTitle, sunBody);
        await log.addAlert(kind: 'sun', label: 'Nắng gắt');
      }
      _sunLatched = true;
    } else if (!reading.sunAlert) {
      _sunLatched = false;
    }

    if (enabled &&
        reading.pressureFalling &&
        !_pressureLatched &&
        reading.status != StationStatus.raining &&
        reading.status != StationStatus.flood) {
      const pressureTitle = 'ÁP SUẤT ĐANG GIẢM';
      final pressureBody =
          'Áp suất giảm — trời có thể sắp mưa. Nên mang theo áo mưa.';
      popup ??= (title: pressureTitle, body: pressureBody);
      await _show(7404, pressureTitle, pressureBody);
      await log.addAlert(kind: 'pressure', label: 'Áp suất giảm');
      _pressureLatched = true;
    } else if (!reading.pressureFalling) {
      _pressureLatched = false;
    }

    await log.notePressure(
      reading.pressure,
      ok: !reading.pressureError,
    );
    return enabled ? popup : null;
  }

  Future<void> _show(int id, String title, String body) async {
    if (kIsWeb) return;
    if (!ready) await init();
    try {
      await _plugin.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'station_alarm_v5',
            'Cảnh báo trạm',
            channelDescription:
                'Hiện trên màn hình khi trời sắp mưa, mưa, áp suất giảm hoặc nắng gắt',
            importance: Importance.max,
            priority: Priority.max,
            category: AndroidNotificationCategory.alarm,
            visibility: NotificationVisibility.public,
            playSound: true,
            enableVibration: true,
            icon: '@drawable/ic_stat_weather',
          ),
        ),
      );
    } catch (error) {
      debugPrint('Không hiện được thông báo: $error');
    }
  }
}
