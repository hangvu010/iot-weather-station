import 'dart:async';
import 'dart:io' show Platform;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:weather_nowcasting/alerts.dart';
import 'package:weather_nowcasting/reading.dart';
import 'package:weather_nowcasting/station_log.dart';

const _watchChannel = MethodChannel('station_watch');

Future<void> _syncWatch(bool enabled) async {
  if (kIsWeb || !Platform.isAndroid) return;
  try {
    await _watchChannel.invokeMethod<void>(enabled ? 'start' : 'stop');
  } catch (_) {}
}

const databaseUrl =
    'https://arduino-weather-station-2173f-default-rtdb.asia-southeast1.firebasedatabase.app';

const firebaseOptions = FirebaseOptions(
  apiKey: 'public-rtdb-client',
  appId: '1:217300000000:android:weather_nowcasting',
  messagingSenderId: '217300000000',
  projectId: 'arduino-weather-station-2173f',
  databaseURL: databaseUrl,
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations(const [
    DeviceOrientation.portraitUp,
  ]);
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(options: firebaseOptions);
    }
    runApp(const WeatherApp());
  } catch (error) {
    runApp(WeatherApp(bootError: error.toString()));
  }
}

class WeatherApp extends StatelessWidget {
  const WeatherApp({super.key, this.bootError});

  final String? bootError;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Trạm thời tiết',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.light,
        scaffoldBackgroundColor: const Color(0xFFF4F7FB),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF3B82F6),
          brightness: Brightness.light,
        ),
        fontFamily: 'Segoe UI',
      ),
      home: bootError == null
          ? const StationScreen()
          : _BootError(message: bootError!),
    );
  }
}

class StationScreen extends StatefulWidget {
  const StationScreen({super.key});

  @override
  State<StationScreen> createState() => _StationScreenState();
}

class _StationScreenState extends State<StationScreen> {
  final _log = StationLog();
  late final StationAlerts _alerts = StationAlerts(log: _log);
  StreamSubscription<DatabaseEvent>? _weatherSub;
  StreamSubscription<DatabaseEvent>? _linkSub;
  Timer? _clockTimer;
  Timer? _ageTimer;

  StationReading? _reading;
  Object? _error;
  bool _loading = true;
  bool _online = false;
  bool _alertsOn = true;
  bool _alertOpen = false;
  bool _stationLive = false;
  int? _seenSeq;
  DateTime? _seqAt;
  DateTime? _receivedAt;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    await _log.load();
    await _alerts.init();
    final enabled = await _alerts.loadEnabled();
    if (mounted) setState(() => _alertsOn = enabled);
    if (enabled) await _syncWatch(true);

    _pushPhoneClock();
    _clockTimer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => _pushPhoneClock(),
    );
    _ageTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      _refreshLive();
      setState(() {});
    });

    _linkSub = FirebaseDatabase.instance.ref('.info/connected').onValue.listen(
      (event) {
        if (!mounted) return;
        setState(() => _online = event.snapshot.value == true);
      },
    );
    _weatherSub = FirebaseDatabase.instance
        .ref('current_weather')
        .onValue
        .listen((event) async {
      if (!mounted) return;
      final value = event.snapshot.value;
      if (value == null) {
        setState(() {
          _loading = false;
          _reading = null;
          _error = null;
        });
        return;
      }
      try {
        final reading = StationReading.parse(value);
        _noteReading(reading);
        setState(() {
          _loading = false;
          _reading = reading;
          _error = null;
          _receivedAt = DateTime.now();
        });
        try {
          final popup = await _alerts.onReading(reading, enabled: _alertsOn);
          if (!mounted) return;
          setState(() {});
          if (popup != null) _popAlert(popup.title, popup.body);
        } catch (error) {
          debugPrint('Không hiện được cảnh báo: $error');
        }
      } catch (error) {
        setState(() {
          _loading = false;
          _error = error;
        });
      }
    }, onError: (Object error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error;
      });
    });
  }

  void _noteReading(StationReading reading) {
    final now = DateTime.now();
    final sampled = reading.sampledAt;
    if (sampled != null) {
      final age = now.difference(sampled).inSeconds;
      _stationLive = age >= -30 && age <= 20;
      _seenSeq = reading.seq;
      _seqAt = now;
      return;
    }
    if (_seenSeq != null &&
        reading.seq != _seenSeq &&
        _seqAt != null &&
        now.difference(_seqAt!).inSeconds <= 20) {
      _stationLive = true;
    }
    if (reading.seq != _seenSeq) {
      _seenSeq = reading.seq;
      _seqAt = now;
    }
  }

  void _refreshLive() {
    final reading = _reading;
    if (reading == null) return;
    final sampled = reading.sampledAt;
    if (sampled != null) {
      final age = DateTime.now().difference(sampled).inSeconds;
      _stationLive = age >= -30 && age <= 20;
      return;
    }
    if (_seqAt != null && DateTime.now().difference(_seqAt!).inSeconds > 15) {
      _stationLive = false;
    }
  }

  void _pushPhoneClock() {
    final now = DateTime.now();
    FirebaseDatabase.instance.ref('phone_clock').set({
      'h': now.hour,
      'm': now.minute,
      's': now.second,
    });
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _ageTimer?.cancel();
    _weatherSub?.cancel();
    _linkSub?.cancel();
    super.dispose();
  }

  void _popAlert(String title, String body) {
    final navigator = Navigator.of(context, rootNavigator: true);
    if (_alertOpen && navigator.canPop()) navigator.pop();
    _alertOpen = true;
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Đã rõ'),
          ),
        ],
      ),
    ).whenComplete(() => _alertOpen = false);
  }

  Future<void> _toggleAlerts(bool value) async {
    setState(() => _alertsOn = value);
    await _alerts.saveEnabled(value);
    await _syncWatch(value);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
              : StationView(
                reading: _reading,
                error: _error?.toString(),
                online: _online,
                alertsOn: _alertsOn,
                onAlerts: _toggleAlerts,
                receivedAt: _receivedAt,
                stationLive: _stationLive,
                alertLog: List<AlertLogEntry>.from(_log.alerts),
                pressureLog: List<PressureSample>.from(_log.pressureWindow),
              ),
      ),
    );
  }
}

class StationView extends StatelessWidget {
  const StationView({
    super.key,
    required this.reading,
    required this.error,
    required this.online,
    required this.alertsOn,
    required this.onAlerts,
    this.receivedAt,
    this.stationLive,
    this.alertLog = const [],
    this.pressureLog = const [],
  });

  final StationReading? reading;
  final String? error;
  final bool online;
  final bool alertsOn;
  final ValueChanged<bool> onAlerts;
  final DateTime? receivedAt;
  final bool? stationLive;
  final List<AlertLogEntry> alertLog;
  final List<PressureSample> pressureLog;

  @override
  Widget build(BuildContext context) {
    final reading = this.reading;
    final live = stationLive ?? online;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
      children: [
        _Header(online: online, fresh: live),
        const SizedBox(height: 18),
        if (error != null) ...[
          _Note(text: error!),
          const SizedBox(height: 12),
        ],
        if (reading == null)
          const _Note(text: 'Chưa có số liệu từ trạm.')
        else ...[
          if (!live)
            const _Note(
              text:
                  'Trạm đang tắt hoặc mất sóng. Số bên dưới là lần gửi cuối, không phải số hiện tại.',
            ),
          if (!live) const SizedBox(height: 12),
          _StatusCard(reading: reading),
          const SizedBox(height: 18),
          _Temperature(reading: reading),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _Metric(
                  label: 'Độ ẩm',
                  value: reading.humidityError ? '—' : '${reading.humidity}%',
                  detail: reading.humidityError ? null : reading.humidityLabel,
                  icon: Icons.water_drop_outlined,
                  tint: const Color(0xFFE7F7FF),
                  ink: const Color(0xFF0369A1),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _Metric(
                  label: 'Ánh sáng',
                  value: reading.lightError ? '—' : '${reading.brightness}%',
                  detail: reading.lightError ? null : reading.lightLabel,
                  icon: Icons.wb_sunny_outlined,
                  tint: const Color(0xFFFFF6D8),
                  ink: const Color(0xFFB45309),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _Metric(
                  label: 'Mực nước',
                  value: reading.waterError ? '—' : '${reading.water} mm',
                  detail: reading.waterError ? null : reading.waterLabel,
                  icon: Icons.waves_rounded,
                  tint: const Color(0xFFE8F0FF),
                  ink: const Color(0xFF1D4ED8),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _Metric(
                  label: 'Áp suất không khí',
                  value: reading.pressureError
                      ? '—'
                      : '${reading.pressure.toStringAsFixed(0)} hPa',
                  detail: reading.pressureError
                      ? null
                      : reading.pressureTrendLabel,
                  icon: Icons.speed_outlined,
                  tint: const Color(0xFFF3E8FF),
                  ink: const Color(0xFF7C3AED),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _AdviceCard(text: reading.pressureAdvice),
          const SizedBox(height: 16),
          _PressureChart(samples: pressureLog),
          const SizedBox(height: 16),
          _AlertHistory(entries: alertLog),
          const SizedBox(height: 16),
          _AlertSwitch(value: alertsOn, onChanged: onAlerts),
          const SizedBox(height: 14),
          Text(
            _stamp(receivedAt, live: live, sampledAt: reading.sampledAt),
            textAlign: TextAlign.center,
            style: const TextStyle(color: Color(0xFF64748B), fontSize: 13),
          ),
        ],
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.online, required this.fresh});

  final bool online;
  final bool fresh;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Expanded(
          child: Text(
            'Trạm thời tiết',
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w700,
              color: Color(0xFF0F172A),
              letterSpacing: -0.4,
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            children: [
              Icon(
                Icons.circle,
                size: 8,
                color: fresh
                    ? const Color(0xFF16A34A)
                    : const Color(0xFFF59E0B),
              ),
              const SizedBox(width: 6),
              Text(
                fresh ? 'Trực tiếp' : (online ? 'Mất trạm' : 'Đang nối'),
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF334155),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.reading});

  final StationReading reading;

  @override
  Widget build(BuildContext context) {
    final look = _look(reading.status);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: look.colors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(28),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(look.icon, color: look.ink, size: 28),
          const SizedBox(height: 12),
          Text(
            reading.title,
            style: TextStyle(
              color: look.ink,
              fontSize: 22,
              fontWeight: FontWeight.w800,
              height: 1.2,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            reading.message,
            style: TextStyle(
              color: look.ink.withValues(alpha: 0.85),
              fontSize: 15,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}

class _Temperature extends StatelessWidget {
  const _Temperature({required this.reading});

  final StationReading reading;

  @override
  Widget build(BuildContext context) {
    final text = reading.temperatureError
        ? '—'
        : reading.temperature.toStringAsFixed(0);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 22),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28),
      ),
      child: Column(
        children: [
          Text(
            text,
            style: const TextStyle(
              fontSize: 84,
              height: 0.95,
              fontWeight: FontWeight.w600,
              color: Color(0xFF0F172A),
              letterSpacing: -2,
            ),
          ),
          const Text(
            '°C',
            style: TextStyle(
              fontSize: 18,
              color: Color(0xFF64748B),
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({
    required this.label,
    required this.value,
    required this.icon,
    required this.tint,
    required this.ink,
    this.detail,
  });

  final String label;
  final String value;
  final String? detail;
  final IconData icon;
  final Color tint;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: tint,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: ink, size: 18),
          ),
          const SizedBox(height: 12),
          Text(
            value,
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: Color(0xFF0F172A),
            ),
          ),
          if (detail != null) ...[
            const SizedBox(height: 2),
            Text(
              detail!,
              style: TextStyle(
                color: ink.withValues(alpha: 0.9),
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(color: Color(0xFF64748B), fontSize: 13),
          ),
        ],
      ),
    );
  }
}

class _AdviceCard extends StatelessWidget {
  const _AdviceCard({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.tips_and_updates_outlined,
            color: Color(0xFF7C3AED),
            size: 22,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Gợi ý thời tiết',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  text,
                  style: const TextStyle(
                    color: Color(0xFF475569),
                    fontSize: 14,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PressureChart extends StatelessWidget {
  const _PressureChart({required this.samples});

  final List<PressureSample> samples;

  @override
  Widget build(BuildContext context) {
    final enough = samples.length >= 2;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Áp suất 2 giờ gần đây',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 16,
              color: Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            enough
                ? 'Đường đi xuống = khí áp giảm, trời dễ xấu hơn.'
                : 'Đang gom mẫu… để app mở khoảng vài phút sẽ có đường.',
            style: const TextStyle(color: Color(0xFF64748B), fontSize: 13),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 120,
            width: double.infinity,
            child: enough
                ? CustomPaint(painter: _PressurePainter(samples))
                : const Center(
                    child: Text(
                      'Chưa đủ dữ liệu',
                      style: TextStyle(color: Color(0xFF94A3B8)),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _PressurePainter extends CustomPainter {
  _PressurePainter(this.samples);

  final List<PressureSample> samples;

  @override
  void paint(Canvas canvas, Size size) {
    if (samples.length < 2) return;
    final minH = samples.map((s) => s.hpa).reduce((a, b) => a < b ? a : b);
    final maxH = samples.map((s) => s.hpa).reduce((a, b) => a > b ? a : b);
    final span = (maxH - minH).abs() < 0.2 ? 0.2 : (maxH - minH);
    final minT = samples.first.at.millisecondsSinceEpoch.toDouble();
    final maxT = samples.last.at.millisecondsSinceEpoch.toDouble();
    final tSpan = (maxT - minT).abs() < 1 ? 1.0 : (maxT - minT);

    final path = Path();
    for (var i = 0; i < samples.length; i++) {
      final s = samples[i];
      final x = ((s.at.millisecondsSinceEpoch - minT) / tSpan) * size.width;
      final y = size.height -
          ((s.hpa - minH) / span) * (size.height - 8) -
          4;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }

    final grid = Paint()
      ..color = const Color(0xFFE2E8F0)
      ..strokeWidth = 1;
    canvas.drawLine(Offset(0, size.height / 2), Offset(size.width, size.height / 2), grid);

    final line = Paint()
      ..color = const Color(0xFF7C3AED)
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(path, line);
  }

  @override
  bool shouldRepaint(covariant _PressurePainter oldDelegate) {
    return oldDelegate.samples != samples;
  }
}

class _AlertHistory extends StatelessWidget {
  const _AlertHistory({required this.entries});

  final List<AlertLogEntry> entries;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Lịch sử cảnh báo',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 16,
              color: Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Sắp mưa / áp suất giảm rồi sau đó có mưa sẽ ghi “Đúng”.',
            style: TextStyle(color: Color(0xFF64748B), fontSize: 13),
          ),
          const SizedBox(height: 10),
          if (entries.isEmpty)
            const Text(
              'Chưa có cảnh báo nào.',
              style: TextStyle(color: Color(0xFF94A3B8), fontSize: 14),
            )
          else
            ...entries.take(8).map((e) {
              final hm =
                  '${e.at.hour.toString().padLeft(2, '0')}:${e.at.minute.toString().padLeft(2, '0')}';
              final mark = e.verified == true
                  ? ' · Đúng'
                  : (e.kind == 'pre_rain' || e.kind == 'pressure'
                      ? ' · Chờ mưa'
                      : '');
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    Text(
                      hm,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF334155),
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        '${e.label}$mark',
                        style: TextStyle(
                          color: e.verified == true
                              ? const Color(0xFF15803D)
                              : const Color(0xFF475569),
                          fontSize: 14,
                          fontWeight: e.verified == true
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }
}

class _AlertSwitch extends StatelessWidget {
  const _AlertSwitch({required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Row(
        children: [
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Thông báo',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                    color: Color(0xFF0F172A),
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'Báo khi trạm chuyển sang mưa, ngập hoặc nắng gắt',
                  style: TextStyle(color: Color(0xFF64748B), fontSize: 13),
                ),
              ],
            ),
          ),
          Switch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(text, style: const TextStyle(color: Color(0xFF334155))),
    );
  }
}

class _BootError extends StatelessWidget {
  const _BootError({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(message),
        ),
      ),
    );
  }
}

class _Look {
  const _Look(this.colors, this.ink, this.icon);

  final List<Color> colors;
  final Color ink;
  final IconData icon;
}

_Look _look(StationStatus? status) {
  return switch (status) {
    StationStatus.sunny => const _Look(
      [Color(0xFFFFF4C2), Color(0xFFFFE08A)],
      Color(0xFF92400E),
      Icons.wb_sunny_rounded,
    ),
    StationStatus.overcast => const _Look(
      [Color(0xFFE8EEF6), Color(0xFFD5DEEA)],
      Color(0xFF334155),
      Icons.cloud_rounded,
    ),
    StationStatus.preRain => const _Look(
      [Color(0xFFFFE8CC), Color(0xFFFFD0A0)],
      Color(0xFF9A3412),
      Icons.thunderstorm_outlined,
    ),
    StationStatus.raining => const _Look(
      [Color(0xFFDDF3FF), Color(0xFFB9E0FF)],
      Color(0xFF075985),
      Icons.water_drop_rounded,
    ),
    StationStatus.flood => const _Look(
      [Color(0xFFFFE4E4), Color(0xFFFFC9C9)],
      Color(0xFF991B1B),
      Icons.flood_rounded,
    ),
    _ => const _Look(
      [Color(0xFFF1F5F9), Color(0xFFE2E8F0)],
      Color(0xFF334155),
      Icons.query_stats_rounded,
    ),
  };
}

String _stamp(DateTime? receivedAt, {required bool live, DateTime? sampledAt}) {
  if (!live) {
    final mark = sampledAt?.toLocal() ?? receivedAt;
    if (mark == null) return 'Trạm đang tắt';
    final hh = mark.hour.toString().padLeft(2, '0');
    final mm = mark.minute.toString().padLeft(2, '0');
    final ss = mark.second.toString().padLeft(2, '0');
    return 'Lần gửi cuối $hh:$mm:$ss';
  }
  if (receivedAt == null) return 'Chưa nhận số liệu';
  final age = DateTime.now().difference(receivedAt).inSeconds;
  final hh = receivedAt.hour.toString().padLeft(2, '0');
  final mm = receivedAt.minute.toString().padLeft(2, '0');
  final ss = receivedAt.second.toString().padLeft(2, '0');
  if (age < 3) return 'Cập nhật $hh:$mm:$ss · vừa xong';
  return 'Cập nhật $hh:$mm:$ss · cách $age giây';
}
