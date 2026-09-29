import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:weather_nowcasting/forecast_ledger.dart';
import 'package:weather_nowcasting/nowcast.dart';
import 'package:weather_nowcasting/outlook.dart';
import 'package:weather_nowcasting/rain_alerts.dart';
import 'package:weather_nowcasting/region_forecast.dart';
import 'package:weather_nowcasting/station_history.dart';

export 'package:weather_nowcasting/nowcast.dart';

const String kDatabaseUrl =
    'https://arduino-weather-station-2173f-default-rtdb.asia-southeast1.firebasedatabase.app';

const FirebaseOptions kFirebaseOptions = FirebaseOptions(
  apiKey: 'public-rtdb-client',
  appId: '1:217300000000:android:weather_nowcasting',
  messagingSenderId: '217300000000',
  projectId: 'arduino-weather-station-2173f',
  databaseURL: kDatabaseUrl,
  storageBucket: 'arduino-weather-station-2173f.appspot.com',
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations(const [
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      statusBarBrightness: Brightness.dark,
      systemNavigationBarColor: AppColors.background,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );

  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(options: kFirebaseOptions);
    }
    _enableDiskPersistence();
    runApp(const WeatherNowcastingApp());
  } catch (error) {
    runApp(BootFailureApp(message: error.toString()));
  }
}

void _enableDiskPersistence() {
  try {
    FirebaseDatabase.instance.setPersistenceEnabled(true);
  } on UnsupportedError {
    // Desktop and web keep the live socket without a disk cache.
  } on FirebaseException {
    // Persistence was already enabled for this process.
  }
}

abstract final class AppColors {
  static const Color background = Color(0xFF0F172A);
  static const Color ink = Color(0xFFF8FAFC);
  static const Color muted = Color(0xFF94A3B8);
  static const Color faint = Color(0xFFCBD5E1);
  static const Color online = Color(0xFF34D399);
  static const Color offline = Color(0xFFF87171);
  static const Color pending = Color(0xFFFBBF24);
  static const Color temperature = Color(0xFFFB923C);
  static const Color humidity = Color(0xFF22D3EE);
  static const Color darkness = Color(0xFFC084FC);
  static const Color water = Color(0xFF60A5FA);
}

class SeverityPalette {
  const SeverityPalette({
    required this.gradient,
    required this.accent,
    required this.badge,
  });

  final List<Color> gradient;
  final Color accent;
  final String badge;

  static SeverityPalette of(AlertSeverity severity) {
    return switch (severity) {
      AlertSeverity.danger => const SeverityPalette(
        gradient: [Color(0xFF7F1D1D), Color(0xFFEF4444)],
        accent: Color(0xFFFECACA),
        badge: 'Nguy hiểm',
      ),
      AlertSeverity.warning => const SeverityPalette(
        gradient: [Color(0xFF0E7490), Color(0xFF22D3EE)],
        accent: Color(0xFFCFFAFE),
        badge: 'Có mưa',
      ),
      AlertSeverity.alert => const SeverityPalette(
        gradient: [Color(0xFF9A3412), Color(0xFFF59E0B)],
        accent: Color(0xFFFEF3C7),
        badge: 'Nguy cơ dông',
      ),
      AlertSeverity.info => const SeverityPalette(
        gradient: [Color(0xFF1E293B), Color(0xFF64748B)],
        accent: Color(0xFFE2E8F0),
        badge: 'Nhiều mây',
      ),
      AlertSeverity.success => const SeverityPalette(
        gradient: [Color(0xFF065F46), Color(0xFFF59E0B)],
        accent: Color(0xFFD1FAE5),
        badge: 'Nắng ráo',
      ),
      AlertSeverity.neutral => const SeverityPalette(
        gradient: [Color(0xFF1E293B), Color(0xFF475569)],
        accent: Color(0xFFE2E8F0),
        badge: 'Theo dõi',
      ),
    };
  }
}

class WeatherNowcastingApp extends StatelessWidget {
  const WeatherNowcastingApp({super.key});

  @override
  Widget build(BuildContext context) {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: AppColors.background,
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFF38BDF8),
        brightness: Brightness.dark,
        surface: AppColors.background,
      ),
    );

    return MaterialApp(
      title: 'Trạm thời tiết khôn',
      debugShowCheckedModeBanner: false,
      theme: base.copyWith(
        textTheme: GoogleFonts.beVietnamProTextTheme(base.textTheme),
        splashFactory: InkSparkle.splashFactory,
        snackBarTheme: SnackBarThemeData(
          behavior: SnackBarBehavior.floating,
          backgroundColor: const Color(0xFF1E293B),
          contentTextStyle: GoogleFonts.beVietnamPro(color: AppColors.ink),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
      home: const StationDashboard(),
    );
  }
}

class BootFailureApp extends StatelessWidget {
  const BootFailureApp({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: AppColors.background,
      ),
      home: Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Không khởi tạo được Firebase',
                  style: GoogleFonts.beVietnamPro(
                    color: AppColors.ink,
                    fontSize: 28,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  message,
                  style: GoogleFonts.beVietnamPro(
                    color: AppColors.muted,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

enum LinkStatus { connecting, online, offline }

class StationDashboard extends StatefulWidget {
  const StationDashboard({super.key});

  @override
  State<StationDashboard> createState() => _StationDashboardState();
}

class _StationDashboardState extends State<StationDashboard> {
  late Stream<DatabaseEvent> _weatherStream;
  late final Stream<DatabaseEvent> _linkStream;
  final RainAlerts _alerts = RainAlerts();
  final List<TrendSample> _samples = [];
  ForecastLedger _ledger = ForecastLedger.empty;
  WeatherReading? _latest;
  WeatherReading? _pendingReading;
  AlertPlan? _toast;
  int _alertRank = 0;
  bool _alertsEnabled = false;
  bool _ingestQueued = false;

  @override
  void initState() {
    super.initState();
    _linkStream = FirebaseDatabase.instance.ref('.info/connected').onValue;
    _weatherStream = FirebaseDatabase.instance.ref('current_weather').onValue;
    _bootAlerts();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    final saved = await StationHistory.load();
    final ledger = await ForecastLedger.load();
    if (!mounted) {
      return;
    }
    setState(() {
      _ledger = ledger;
      if (saved.isEmpty) {
        return;
      }
      _samples
        ..clear()
        ..addAll(saved);
    });
  }

  Future<void> _bootAlerts() async {
    final saved = await _alerts.loadEnabled();
    await _alerts.init();
    var granted = false;
    if (saved && !kIsWeb) {
      granted = await _alerts.ensurePermission();
    } else if (saved) {
      granted = await _alerts.hasPermission();
    }
    if (!mounted) {
      return;
    }
    setState(() => _alertsEnabled = saved && granted);
    final reading = _latest;
    if (_alertsEnabled && reading != null) {
      _alertRank = 0;
      _raiseAlert(reading);
    }
  }

  Future<void> _setAlerts(bool enabled) async {
    if (!enabled) {
      await _alerts.saveEnabled(false);
      if (!mounted) {
        return;
      }
      setState(() => _alertsEnabled = false);
      return;
    }
    final granted = await _alerts.ensurePermission();
    if (!mounted) {
      return;
    }
    if (!granted) {
      await _alerts.saveEnabled(false);
      if (!mounted) {
        return;
      }
      setState(() => _alertsEnabled = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Máy đang chặn thông báo. Hãy bật quyền thông báo cho ứng dụng rồi thử lại.',
          ),
        ),
      );
      return;
    }
    await _alerts.saveEnabled(true);
    if (!mounted) {
      return;
    }
    setState(() => _alertsEnabled = true);
    final reading = _latest;
    if (reading != null) {
      _alertRank = 0;
      _raiseAlert(reading);
    }
  }

  void _ingest(WeatherReading reading) {
    _pendingReading = reading;
    if (_ingestQueued) {
      return;
    }
    _ingestQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _ingestQueued = false;
      final next = _pendingReading;
      if (!mounted || next == null) {
        return;
      }
      final now = DateTime.now();
      final last = _samples.isEmpty ? null : _samples.last;
      final store =
          last == null ||
          last.humidity != next.humidity ||
          last.light != next.light ||
          last.water != next.water ||
          now.difference(last.at) >= const Duration(seconds: 20);
      final samples = List<TrendSample>.of(_samples);
      if (store) {
        samples.add(
          TrendSample(
            at: now,
            humidity: next.humidity,
            light: next.light,
            water: next.water,
          ),
        );
        if (samples.length > 36) {
          samples.removeAt(0);
        }
      }
      final outlook = buildOutlook(
        temperature: next.temperature,
        humidity: next.humidity,
        light: next.light,
        water: next.water,
        samples: samples,
        now: now,
      );
      final soon = outlook.slots.firstWhere((slot) => slot.minutesAhead == 15);
      final ledger = _ledger.consider(
        at: now,
        water: next.water,
        expectedRain: rainRank(soon.nowcast.state) > 0,
      );
      final ledgerChanged = !identical(ledger, _ledger);
      if (store || ledgerChanged) {
        setState(() {
          if (store) {
            _samples
              ..clear()
              ..addAll(samples);
          }
          _ledger = ledger;
        });
      }
      if (store) {
        StationHistory.save(List<TrendSample>.of(_samples));
      }
      if (ledgerChanged) {
        ForecastLedger.save(ledger);
      }
      _raiseAlert(next);
    });
  }

  void _raiseAlert(WeatherReading reading) {
    final outlook = buildOutlook(
      temperature: reading.temperature,
      humidity: reading.humidity,
      light: reading.light,
      water: reading.water,
      samples: _samples,
    );
    final plan = planRainAlert(
      outlook: outlook,
      previousRank: _alertRank,
      enabled: _alertsEnabled,
    );
    _alertRank = plan.nextRank;
    if (!plan.shouldNotify) {
      return;
    }
    _alerts.show(title: plan.title, body: plan.body);
    if (!mounted) {
      return;
    }
    setState(() => _toast = plan);
  }

  LinkStatus _linkStatus(AsyncSnapshot<DatabaseEvent> snapshot) {
    if (snapshot.hasError) {
      return LinkStatus.offline;
    }
    final value = snapshot.data?.snapshot.value;
    if (value is bool) {
      return value ? LinkStatus.online : LinkStatus.offline;
    }
    if (snapshot.connectionState == ConnectionState.waiting) {
      return LinkStatus.connecting;
    }
    return LinkStatus.offline;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Stack(
        children: [
          const _AmbientBackground(),
          SafeArea(
            child: StreamBuilder<DatabaseEvent>(
              stream: _linkStream,
              builder: (context, linkSnapshot) {
                final link = _linkStatus(linkSnapshot);
                return StreamBuilder<DatabaseEvent>(
                  stream: _weatherStream,
                  builder: (context, weatherSnapshot) {
                    final board = _readBoard(weatherSnapshot);
                    return Column(
                      children: [
                        _Header(link: link),
                        Expanded(
                          child: _BoardBody(
                            board: board,
                            samples: _samples,
                            scoreLine: _ledger.scoreLine,
                            alertsEnabled: _alertsEnabled,
                            toast: _toast,
                            onAlertsChanged: _setAlerts,
                            onDismissToast: () => setState(() => _toast = null),
                          ),
                        ),
                      ],
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  _Board _readBoard(AsyncSnapshot<DatabaseEvent> snapshot) {
    if (snapshot.hasData) {
      final event = snapshot.data!;
      final raw = event.snapshot.value;
      if (raw == null) {
        return _Board(
          reading: _latest,
          error: _latest == null
              ? 'Chưa có dữ liệu tại /current_weather.'
              : null,
          loading: false,
        );
      }
      try {
        final reading = WeatherReading.parse(raw);
        _latest = reading;
        _ingest(reading);
        return _Board(reading: reading, error: null, loading: false);
      } on FormatException catch (error) {
        return _Board(reading: _latest, error: error.message, loading: false);
      }
    }

    if (snapshot.hasError) {
      return _Board(
        reading: _latest,
        error: 'Mất luồng dữ liệu: ${snapshot.error}',
        loading: false,
      );
    }

    return _Board(reading: _latest, error: null, loading: _latest == null);
  }
}

class _Board {
  const _Board({
    required this.reading,
    required this.error,
    required this.loading,
  });

  final WeatherReading? reading;
  final String? error;
  final bool loading;
}

class _AmbientBackground extends StatelessWidget {
  const _AmbientBackground();

  @override
  Widget build(BuildContext context) {
    return const IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(color: AppColors.background),
        child: Stack(
          children: [
            Positioned(
              top: -90,
              right: -50,
              child: _Glow(color: Color(0xFF1D4ED8), diameter: 280),
            ),
            Positioned(
              top: 220,
              left: -80,
              child: _Glow(color: Color(0xFF0F766E), diameter: 240),
            ),
            Positioned(
              bottom: 40,
              right: -30,
              child: _Glow(color: Color(0xFF9A3412), diameter: 200),
            ),
          ],
        ),
      ),
    );
  }
}

class _Glow extends StatelessWidget {
  const _Glow({required this.color, required this.diameter});

  final Color color;
  final double diameter;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: diameter,
      height: diameter,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [color.withValues(alpha: 0.42), color.withValues(alpha: 0)],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.link});

  final LinkStatus link;

  @override
  Widget build(BuildContext context) {
    final (Color color, String label, bool pulse) = switch (link) {
      LinkStatus.online => (AppColors.online, 'Trực tuyến', true),
      LinkStatus.offline => (AppColors.offline, 'Ngoại tuyến', false),
      LinkStatus.connecting => (AppColors.pending, 'Đang kết nối', true),
    };

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              gradient: const LinearGradient(
                colors: [Color(0xFF38BDF8), Color(0xFF6366F1)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF38BDF8).withValues(alpha: 0.35),
                  blurRadius: 18,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: const Icon(Icons.satellite_alt_rounded, color: Colors.white),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Trạm thời tiết khôn',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.beVietnamPro(
                    color: AppColors.ink,
                    fontSize: 16,
                    height: 1.15,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Nowcast tại cảm biến',
                  style: GoogleFonts.beVietnamPro(
                    color: AppColors.muted,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          _StatusPill(color: color, label: label, pulse: pulse),
        ],
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({
    required this.color,
    required this.label,
    required this.pulse,
  });

  final Color color;
  final String label;
  final bool pulse;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _LiveDot(color: color, pulse: pulse),
            const SizedBox(width: 6),
            Text(
              label,
              style: GoogleFonts.beVietnamPro(
                color: color,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LiveDot extends StatefulWidget {
  const _LiveDot({required this.color, required this.pulse});

  final Color color;
  final bool pulse;

  @override
  State<_LiveDot> createState() => _LiveDotState();
}

class _LiveDotState extends State<_LiveDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 12,
      height: 12,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          final t = widget.pulse ? _controller.value : 0.0;
          return Stack(
            alignment: Alignment.center,
            children: [
              Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: widget.color.withValues(alpha: (1 - t) * 0.45),
                ),
              ),
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: widget.color,
                  boxShadow: [
                    BoxShadow(
                      color: widget.color.withValues(alpha: 0.8),
                      blurRadius: 6,
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _BoardBody extends StatelessWidget {
  const _BoardBody({
    required this.board,
    required this.samples,
    required this.scoreLine,
    required this.alertsEnabled,
    required this.toast,
    required this.onAlertsChanged,
    required this.onDismissToast,
  });

  final _Board board;
  final List<TrendSample> samples;
  final String? scoreLine;
  final bool alertsEnabled;
  final AlertPlan? toast;
  final ValueChanged<bool> onAlertsChanged;
  final VoidCallback onDismissToast;

  @override
  Widget build(BuildContext context) {
    final reading = board.reading;
    if (board.loading || reading == null) {
      return _LoadingOrError(message: board.error, loading: board.loading);
    }

    final nowcast = evaluateNowcasting(
      temperature: reading.temperature,
      humidity: reading.humidity,
      light: reading.light,
      water: reading.water,
    );
    final outlook = buildOutlook(
      temperature: reading.temperature,
      humidity: reading.humidity,
      light: reading.light,
      water: reading.water,
      samples: samples,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 720;
        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
          children: [
            if (board.error != null) ...[
              _InlineNotice(message: board.error!),
              const SizedBox(height: 12),
            ],
            if (toast != null) ...[
              _AlertToast(plan: toast!, onDismiss: onDismissToast),
              const SizedBox(height: 12),
            ],
            Text(
              'CẢM BIẾN TRỰC TIẾP',
              style: GoogleFonts.beVietnamPro(
                color: AppColors.muted,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.3,
              ),
            ),
            const SizedBox(height: 12),
            _SensorGrid(reading: reading, columns: wide ? 4 : 2),
            const SizedBox(height: 22),
            Text(
              'DỰ BÁO THỜI TIẾT',
              style: GoogleFonts.beVietnamPro(
                color: AppColors.muted,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.3,
              ),
            ),
            const SizedBox(height: 12),
            NowcastBanner(result: nowcast),
            const SizedBox(height: 16),
            _ForecastDeck(outlook: outlook, scoreLine: scoreLine),
            const SizedBox(height: 14),
            _AlertSwitch(enabled: alertsEnabled, onChanged: onAlertsChanged),
            const SizedBox(height: 22),
            const _RegionSection(),
          ],
        );
      },
    );
  }
}

class _ForecastDeck extends StatelessWidget {
  const _ForecastDeck({required this.outlook, required this.scoreLine});

  final StationOutlook outlook;
  final String? scoreLine;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 132,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: outlook.slots.length,
            separatorBuilder: (context, index) => const SizedBox(width: 10),
            itemBuilder: (context, index) {
              return _ForecastCard(
                slot: outlook.slots[index],
                emphasized: index == 0,
              );
            },
          ),
        ),
        if (scoreLine != null) ...[
          const SizedBox(height: 10),
          Text(
            scoreLine!,
            style: GoogleFonts.beVietnamPro(
              color: AppColors.muted,
              fontSize: 12,
              height: 1.35,
            ),
          ),
        ],
      ],
    );
  }
}

class _RegionSection extends StatefulWidget {
  const _RegionSection();

  @override
  State<_RegionSection> createState() => _RegionSectionState();
}

class _RegionSectionState extends State<_RegionSection> {
  late final Future<RegionForecast> _future = fetchRegionForecast();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'DỰ BÁO VÙNG · HÀ NỘI',
          style: GoogleFonts.beVietnamPro(
            color: AppColors.muted,
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.3,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'TP. Hà Nội, 24 giờ tới. Chỉ để so sánh với nowcast tại cảm biến.',
          style: GoogleFonts.beVietnamPro(
            color: AppColors.muted,
            fontSize: 12,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 12),
        FutureBuilder<RegionForecast>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const GlassPanel(
                child: Row(
                  children: [
                    SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    SizedBox(width: 12),
                    Expanded(child: Text('Đang lấy dự báo vùng...')),
                  ],
                ),
              );
            }
            if (snapshot.hasError || snapshot.data == null) {
              return GlassPanel(
                child: Text(
                  'Chưa lấy được dự báo vùng. Nowcast tại cảm biến vẫn chạy độc lập.',
                  style: GoogleFonts.beVietnamPro(
                    color: AppColors.faint,
                    height: 1.4,
                  ),
                ),
              );
            }
            final forecast = snapshot.data!;
            return GlassPanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${forecast.placeName} · ${forecast.source}',
                    style: GoogleFonts.beVietnamPro(
                      color: AppColors.ink,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Mô hình khu vực, không đọc cảm biến của trạm.',
                    style: GoogleFonts.beVietnamPro(
                      color: AppColors.muted,
                      fontSize: 12,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 118,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: forecast.hours.length,
                      separatorBuilder: (context, index) =>
                          const SizedBox(width: 8),
                      itemBuilder: (context, index) {
                        final hour = forecast.hours[index];
                        final clock =
                            '${hour.time.hour.toString().padLeft(2, '0')}:${hour.time.minute.toString().padLeft(2, '0')}';
                        return Container(
                          width: 96,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: const Color(0xFF1E293B),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.08),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                clock,
                                style: GoogleFonts.beVietnamPro(
                                  color: AppColors.muted,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const Spacer(),
                              Text(
                                hour.summary,
                                style: GoogleFonts.beVietnamPro(
                                  color: AppColors.ink,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                '${hour.temperatureC.toStringAsFixed(0)}°C',
                                style: GoogleFonts.beVietnamPro(
                                  color: AppColors.faint,
                                  fontSize: 12,
                                ),
                              ),
                              Text(
                                '${hour.precipChance}% mưa',
                                style: GoogleFonts.beVietnamPro(
                                  color: const Color(0xFF93C5FD),
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}

class _ForecastCard extends StatelessWidget {
  const _ForecastCard({required this.slot, required this.emphasized});

  final ForecastSlot slot;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final palette = SeverityPalette.of(slot.nowcast.severity);
    return Container(
      width: 118,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          colors: [
            palette.gradient.first.withValues(alpha: emphasized ? 0.95 : 0.55),
            palette.gradient.last.withValues(alpha: emphasized ? 0.85 : 0.35),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(
          color: Colors.white.withValues(alpha: emphasized ? 0.38 : 0.12),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            slot.label,
            style: GoogleFonts.beVietnamPro(
              color: Colors.white.withValues(alpha: 0.86),
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
          const Spacer(),
          Icon(slot.nowcast.icon, color: Colors.white, size: 26),
          const SizedBox(height: 8),
          Text(
            shortForecastLabel(slot.nowcast.state),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.beVietnamPro(
              color: Colors.white,
              fontSize: 14,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _AlertSwitch extends StatelessWidget {
  const _AlertSwitch({required this.enabled, required this.onChanged});

  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final hint = kIsWeb
        ? 'Bật công tắc để trình duyệt hỏi quyền, rồi gửi thông báo ngay khi dự báo sắp mưa.'
        : 'Gửi thông báo về máy ngay khi nowcast thấy sắp mưa, đang mưa hoặc ngập.';
    return GlassPanel(
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      radius: 20,
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              gradient: const LinearGradient(
                colors: [Color(0xFFF59E0B), Color(0xFFEF4444)],
              ),
            ),
            child: const Icon(
              Icons.notifications_active_rounded,
              color: Colors.white,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Báo mưa trên máy',
                  style: GoogleFonts.beVietnamPro(
                    color: AppColors.ink,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  hint,
                  style: GoogleFonts.beVietnamPro(
                    color: AppColors.muted,
                    fontSize: 11.5,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
          Switch(value: enabled, onChanged: onChanged),
        ],
      ),
    );
  }
}

class _AlertToast extends StatelessWidget {
  const _AlertToast({required this.plan, required this.onDismiss});

  final AlertPlan plan;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(
          colors: [Color(0xFF9A3412), Color(0xFFF59E0B)],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
        child: Row(
          children: [
            const Icon(Icons.notifications_active_rounded, color: Colors.white),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    plan.title,
                    style: GoogleFonts.beVietnamPro(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    plan.body,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.beVietnamPro(
                      color: Colors.white.withValues(alpha: 0.92),
                      fontSize: 12,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: onDismiss,
              icon: const Icon(Icons.close_rounded, color: Colors.white),
            ),
          ],
        ),
      ),
    );
  }
}

class _LoadingOrError extends StatelessWidget {
  const _LoadingOrError({required this.message, required this.loading});

  final String? message;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: GlassPanel(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (loading)
                const SizedBox(
                  width: 28,
                  height: 28,
                  child: CircularProgressIndicator(strokeWidth: 2.4),
                )
              else
                const Icon(
                  Icons.cloud_off_rounded,
                  color: AppColors.offline,
                  size: 32,
                ),
              const SizedBox(height: 14),
              Text(
                loading
                    ? 'Đang chờ bản tin trạm...'
                    : 'Chưa hiển thị được dữ liệu',
                textAlign: TextAlign.center,
                style: GoogleFonts.beVietnamPro(
                  color: AppColors.ink,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (message != null) ...[
                const SizedBox(height: 8),
                Text(
                  message!,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.beVietnamPro(
                    color: AppColors.muted,
                    height: 1.4,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _InlineNotice extends StatelessWidget {
  const _InlineNotice({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      radius: 16,
      child: Row(
        children: [
          const Icon(
            Icons.error_outline_rounded,
            color: AppColors.pending,
            size: 18,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: GoogleFonts.beVietnamPro(
                color: AppColors.faint,
                fontSize: 12,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class NowcastBanner extends StatelessWidget {
  const NowcastBanner({super.key, required this.result});

  final NowcastResult result;

  @override
  Widget build(BuildContext context) {
    final palette = SeverityPalette.of(result.severity);
    return ClipRRect(
      borderRadius: BorderRadius.circular(28),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: palette.gradient,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(28),
          boxShadow: [
            BoxShadow(
              color: palette.gradient.last.withValues(alpha: 0.28),
              blurRadius: 28,
              offset: const Offset(0, 16),
            ),
          ],
        ),
        child: Stack(
          children: [
            Positioned(
              right: -20,
              top: -30,
              child: Icon(
                result.icon,
                size: 150,
                color: Colors.white.withValues(alpha: 0.08),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const _LiveClock(),
                      const Spacer(),
                      _Badge(label: palette.badge),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.22),
                          ),
                        ),
                        child: Icon(result.icon, color: Colors.white, size: 28),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Text(
                    result.title,
                    style: GoogleFonts.beVietnamPro(
                      color: Colors.white,
                      fontSize: 26,
                      height: 1.15,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.4,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    result.message,
                    style: GoogleFonts.beVietnamPro(
                      color: Colors.white.withValues(alpha: 0.92),
                      fontSize: 14.5,
                      height: 1.45,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LiveClock extends StatefulWidget {
  const _LiveClock();

  @override
  State<_LiveClock> createState() => _LiveClockState();
}

class _LiveClockState extends State<_LiveClock> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    String two(int value) => value.toString().padLeft(2, '0');
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          Icons.schedule_rounded,
          color: Colors.white.withValues(alpha: 0.92),
          size: 16,
        ),
        const SizedBox(width: 6),
        Text(
          '${two(now.hour)}:${two(now.minute)}:${two(now.second)}',
          style: GoogleFonts.beVietnamPro(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.4,
          ),
        ),
      ],
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.28)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Text(
          label,
          style: GoogleFonts.beVietnamPro(
            color: Colors.white,
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

class _SensorGrid extends StatelessWidget {
  const _SensorGrid({required this.reading, required this.columns});

  final WeatherReading reading;
  final int columns;

  @override
  Widget build(BuildContext context) {
    final brightness = (100 - reading.light).clamp(0, 100);
    final cards = [
      SensorCard(
        label: 'Nhiệt độ',
        caption: 'Thang 0–50°C',
        value: reading.temperature.toStringAsFixed(1),
        unit: '°C',
        progress: (reading.temperature / 50).clamp(0, 1).toDouble(),
        icon: Icons.thermostat_rounded,
        accent: AppColors.temperature,
      ),
      SensorCard(
        label: 'Độ ẩm',
        caption: 'Thang 0–100%',
        value: '${reading.humidity}',
        unit: '%',
        progress: (reading.humidity / 100).clamp(0, 1).toDouble(),
        icon: Icons.water_drop_rounded,
        accent: AppColors.humidity,
        ring: true,
      ),
      SensorCard(
        label: 'Lượng mưa',
        caption: 'Thang 0–40 mm',
        value: '${reading.water}',
        unit: 'mm',
        progress: (reading.water / 40).clamp(0, 1).toDouble(),
        icon: Icons.umbrella_rounded,
        accent: AppColors.water,
      ),
      SensorCard(
        label: 'Chỉ số ánh sáng',
        caption: '0% tối · 100% sáng nhất',
        value: '$brightness',
        unit: '%',
        progress: (brightness / 100).clamp(0, 1).toDouble(),
        icon: Icons.light_mode_rounded,
        accent: const Color(0xFFFBBF24),
      ),
    ];

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: cards.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        mainAxisSpacing: 14,
        crossAxisSpacing: 14,
        mainAxisExtent: 198,
      ),
      itemBuilder: (context, index) => cards[index],
    );
  }
}

class SensorCard extends StatelessWidget {
  const SensorCard({
    super.key,
    required this.label,
    required this.caption,
    required this.value,
    required this.unit,
    required this.progress,
    required this.icon,
    required this.accent,
    this.ring = false,
  });

  final String label;
  final String caption;
  final String value;
  final String unit;
  final double progress;
  final IconData icon;
  final Color accent;
  final bool ring;

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: accent, size: 18),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.beVietnamPro(
                    color: AppColors.faint,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (ring) ...[
            Expanded(
              child: Center(
                child: _RingGauge(
                  progress: progress,
                  color: accent,
                  value: value,
                  unit: unit,
                ),
              ),
            ),
            Text(
              caption,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.beVietnamPro(
                color: AppColors.muted,
                fontSize: 11,
              ),
            ),
          ] else ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      value,
                      style: GoogleFonts.beVietnamPro(
                        color: AppColors.ink,
                        fontSize: 34,
                        fontWeight: FontWeight.w700,
                        height: 1,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  unit,
                  style: GoogleFonts.beVietnamPro(
                    color: accent,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const Spacer(),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 8,
                backgroundColor: Colors.white.withValues(alpha: 0.08),
                color: accent,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              caption,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.beVietnamPro(
                color: AppColors.muted,
                fontSize: 11,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _RingGauge extends StatelessWidget {
  const _RingGauge({
    required this.progress,
    required this.color,
    required this.value,
    required this.unit,
  });

  final double progress;
  final Color color;
  final String value;
  final String unit;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 96,
      height: 96,
      child: CustomPaint(
        painter: _RingPainter(progress: progress, color: color),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                value,
                style: GoogleFonts.beVietnamPro(
                  color: AppColors.ink,
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  height: 1,
                ),
              ),
              Text(
                unit,
                style: GoogleFonts.beVietnamPro(
                  color: color,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({required this.progress, required this.color});

  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 8.0;
    final rect = Offset.zero & size;
    final arc = rect.deflate(stroke / 2);
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = Colors.white.withValues(alpha: 0.08);
    final value = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = color;
    canvas.drawArc(arc, 0, math.pi * 2, false, track);
    canvas.drawArc(
      arc,
      -math.pi / 2,
      math.pi * 2 * progress.clamp(0, 1),
      false,
      value,
    );
  }

  @override
  bool shouldRepaint(covariant _RingPainter oldDelegate) {
    return oldDelegate.progress != progress || oldDelegate.color != color;
  }
}

class GlassPanel extends StatelessWidget {
  const GlassPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.radius = 24,
  });

  final Widget child;
  final EdgeInsets padding;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                Colors.white.withValues(alpha: 0.12),
                Colors.white.withValues(alpha: 0.05),
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.22),
                blurRadius: 24,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}
