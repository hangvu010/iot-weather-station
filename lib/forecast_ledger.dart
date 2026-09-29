import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class ForecastTicket {
  const ForecastTicket({
    required this.at,
    required this.water,
    required this.expectedRain,
  });

  final DateTime at;
  final int water;
  final bool expectedRain;
}

class ForecastVerdict {
  const ForecastVerdict({
    required this.at,
    required this.expectedRain,
    required this.actualRain,
  });

  final DateTime at;
  final bool expectedRain;
  final bool actualRain;

  bool get matched => expectedRain == actualRain;
}

class ForecastLedger {
  const ForecastLedger({required this.pending, required this.verdicts});

  static const empty = ForecastLedger(pending: null, verdicts: []);
  static const storageKey = 'forecast_ledger_v1';
  static const maxVerdicts = 20;
  static const horizon = Duration(minutes: 15);

  final ForecastTicket? pending;
  final List<ForecastVerdict> verdicts;

  int get hits => verdicts.where((verdict) => verdict.matched).length;

  String? get scoreLine {
    if (verdicts.isEmpty) {
      return null;
    }
    return 'Đối chiếu 15 phút: $hits/${verdicts.length} lần khớp với lượng mưa đo sau đó.';
  }

  ForecastLedger consider({
    required DateTime at,
    required int water,
    required bool expectedRain,
  }) {
    final open = pending;
    if (open == null) {
      return ForecastLedger(
        pending: ForecastTicket(
          at: at,
          water: water,
          expectedRain: expectedRain,
        ),
        verdicts: verdicts,
      );
    }
    if (at.difference(open.at) < horizon) {
      return this;
    }
    final actualRain = water > open.water || water > 1;
    final next = [
      ...verdicts,
      ForecastVerdict(
        at: at,
        expectedRain: open.expectedRain,
        actualRain: actualRain,
      ),
    ];
    final kept = next.length > maxVerdicts
        ? next.sublist(next.length - maxVerdicts)
        : next;
    return ForecastLedger(
      pending: ForecastTicket(at: at, water: water, expectedRain: expectedRain),
      verdicts: kept,
    );
  }

  static Future<ForecastLedger> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(storageKey);
    if (raw == null || raw.isEmpty) {
      return empty;
    }
    final decoded = jsonDecode(raw);
    if (decoded is! Map) {
      return empty;
    }
    final verdictsRaw = decoded['verdicts'];
    return ForecastLedger(
      pending: _ticket(decoded['pending']),
      verdicts: [
        for (final item in verdictsRaw is List ? verdictsRaw : const [])
          ?_verdict(item),
      ],
    );
  }

  static Future<void> save(ForecastLedger ledger) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      storageKey,
      jsonEncode({
        'pending': ledger.pending == null
            ? null
            : {
                'at': ledger.pending!.at.toUtc().toIso8601String(),
                'water': ledger.pending!.water,
                'expectedRain': ledger.pending!.expectedRain,
              },
        'verdicts': [
          for (final verdict in ledger.verdicts)
            {
              'at': verdict.at.toUtc().toIso8601String(),
              'expectedRain': verdict.expectedRain,
              'actualRain': verdict.actualRain,
            },
        ],
      }),
    );
  }
}

ForecastTicket? _ticket(Object? raw) {
  if (raw is! Map) {
    return null;
  }
  final at = DateTime.tryParse('${raw['at']}');
  if (at == null) {
    return null;
  }
  return ForecastTicket(
    at: at.toLocal(),
    water: raw['water'] is num ? (raw['water'] as num).round() : 0,
    expectedRain: raw['expectedRain'] == true,
  );
}

ForecastVerdict? _verdict(Object? raw) {
  if (raw is! Map) {
    return null;
  }
  final at = DateTime.tryParse('${raw['at']}');
  if (at == null) {
    return null;
  }
  return ForecastVerdict(
    at: at.toLocal(),
    expectedRain: raw['expectedRain'] == true,
    actualRain: raw['actualRain'] == true,
  );
}
