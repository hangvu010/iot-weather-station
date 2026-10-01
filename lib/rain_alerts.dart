import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

class RainAlerts {
  RainAlerts();

  static const _prefKey = 'rain_alerts_enabled';
  static const _sunLatchedKey = 'sun_alert_latched';
  static const _notificationId = 7401;
  static const _morningId = 7402;
  static const _sunId = 7403;

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _ready = false;
  bool _clockReady = false;

  bool get systemReady => _ready;

  Future<bool> loadEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_prefKey) ?? true;
  }

  Future<void> saveEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefKey, value);
  }

  Future<bool> loadSunLatched() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_sunLatchedKey) ?? false;
  }

  Future<void> saveSunLatched(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_sunLatchedKey, value);
  }

  Future<void> init() async {
    if (_ready) {
      return;
    }
    try {
      final ok = await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
          macOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
          windows: WindowsInitializationSettings(
            appName: 'Trạm thời tiết khôn',
            appUserModelId: 'FPT.TramThoiTietKhon',
            guid: '7c3e1a20-9b4d-4f6a-8c21-5d0e6a1b2c3d',
          ),
          web: WebInitializationSettings(),
        ),
      );
      _ready = ok ?? false;
    } catch (error) {
      _ready = false;
      debugPrint('Không khởi tạo được thông báo: $error');
    }
  }

  Future<bool> hasPermission() async {
    await init();
    if (kIsWeb) {
      final web = _plugin
          .resolvePlatformSpecificImplementation<
            WebFlutterLocalNotificationsPlugin
          >();
      return web?.permissionStatus == WebNotificationPermission.granted;
    }
    if (defaultTargetPlatform == TargetPlatform.android) {
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      return await android?.areNotificationsEnabled() ?? false;
    }
    return _ready;
  }

  /// Must run from a user gesture on the web, or the browser will reject it.
  Future<bool> ensurePermission() async {
    await init();
    if (!_ready && !kIsWeb) {
      return false;
    }
    if (kIsWeb) {
      final web = _plugin
          .resolvePlatformSpecificImplementation<
            WebFlutterLocalNotificationsPlugin
          >();
      if (web == null) {
        return false;
      }
      if (web.permissionStatus == WebNotificationPermission.granted) {
        return true;
      }
      if (web.permissionStatus == WebNotificationPermission.denied) {
        return false;
      }
      return await web.requestNotificationsPermission() ?? false;
    }
    if (defaultTargetPlatform == TargetPlatform.android) {
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      final granted = await android?.requestNotificationsPermission();
      if (granted != null) {
        return granted;
      }
      return await android?.areNotificationsEnabled() ?? false;
    }
    if (defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS) {
      final ios = defaultTargetPlatform == TargetPlatform.iOS
          ? _plugin
                .resolvePlatformSpecificImplementation<
                  IOSFlutterLocalNotificationsPlugin
                >()
                ?.requestPermissions(alert: true, badge: true, sound: true)
          : _plugin
                .resolvePlatformSpecificImplementation<
                  MacOSFlutterLocalNotificationsPlugin
                >()
                ?.requestPermissions(alert: true, badge: true, sound: true);
      return await ios ?? false;
    }
    return _ready;
  }

  Future<void> show({required String title, required String body}) async {
    await _show(
      id: _notificationId,
      title: title,
      body: body,
      channelId: 'rain_nowcast',
      channelName: 'Cảnh báo mưa',
      channelDescription:
          'Thông báo khi trạm dự báo sắp có mưa, đang mưa hoặc ngập.',
    );
  }

  Future<void> showSun({required String title, required String body}) async {
    await _show(
      id: _sunId,
      title: title,
      body: body,
      channelId: 'sun_nowcast',
      channelName: 'Cảnh báo nắng',
      channelDescription: 'Thông báo khi trạm đo trời quá nắng, kèm lời khuyên mặc áo và uống nước.',
    );
  }

  Future<void> scheduleMorningBrief({
    required String title,
    required String body,
  }) async {
    if (!_ready) {
      return;
    }
    _ensureClock();
    final now = tz.TZDateTime.now(tz.local);
    var scheduled = tz.TZDateTime(tz.local, now.year, now.month, now.day, 7);
    if (!scheduled.isAfter(now)) {
      scheduled = scheduled.add(const Duration(days: 1));
    }
    final details = _details(
      channelId: 'station_morning',
      channelName: 'Bản tin 7 giờ',
      channelDescription:
          'Bản tin thời tiết tại trạm, mỗi ngày lúc 7 giờ sáng.',
    );
    try {
      await _plugin.zonedSchedule(
        id: _morningId,
        title: title,
        body: body,
        scheduledDate: scheduled,
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.time,
      );
    } catch (error) {
      try {
        await _plugin.zonedSchedule(
          id: _morningId,
          title: title,
          body: body,
          scheduledDate: scheduled,
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          matchDateTimeComponents: DateTimeComponents.time,
        );
      } catch (fallback) {
        debugPrint('Không đặt được bản tin 7 giờ: $fallback');
      }
    }
  }

  Future<void> cancelMorningBrief() async {
    if (!_ready) {
      return;
    }
    try {
      await _plugin.cancel(id: _morningId);
    } catch (error) {
      debugPrint('Không hủy được bản tin 7 giờ: $error');
    }
  }

  Future<void> _show({
    required int id,
    required String title,
    required String body,
    required String channelId,
    required String channelName,
    required String channelDescription,
  }) async {
    if (!_ready) {
      return;
    }
    try {
      await _plugin.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: _details(
          channelId: channelId,
          channelName: channelName,
          channelDescription: channelDescription,
        ),
      );
    } catch (error) {
      debugPrint('Không gửi được thông báo: $error');
    }
  }

  NotificationDetails _details({
    required String channelId,
    required String channelName,
    required String channelDescription,
  }) {
    return NotificationDetails(
      android: AndroidNotificationDetails(
        channelId,
        channelName,
        channelDescription: channelDescription,
        importance: Importance.max,
        priority: Priority.high,
        icon: '@mipmap/ic_launcher',
      ),
      iOS: const DarwinNotificationDetails(
        presentAlert: true,
        presentBanner: true,
        presentList: true,
        presentSound: true,
      ),
      macOS: const DarwinNotificationDetails(
        presentAlert: true,
        presentBanner: true,
        presentList: true,
        presentSound: true,
      ),
    );
  }

  void _ensureClock() {
    if (_clockReady) {
      return;
    }
    tzdata.initializeTimeZones();
    try {
      tz.setLocalLocation(tz.getLocation('Asia/Ho_Chi_Minh'));
    } catch (_) {
      tz.setLocalLocation(tz.getLocation('Asia/Bangkok'));
    }
    _clockReady = true;
  }
}
