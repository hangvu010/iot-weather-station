import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class AlertLogEntry {
  const AlertLogEntry({
    required this.at,
    required this.kind,
    required this.label,
    this.verified,
  });

  final DateTime at;
  final String kind;
  final String label;

  /// true = sau đó có mưa; false = chưa thấy mưa trong cửa sổ; null = chưa đối chiếu
  final bool? verified;

  AlertLogEntry copyWith({bool? verified}) {
    return AlertLogEntry(
      at: at,
      kind: kind,
      label: label,
      verified: verified ?? this.verified,
    );
  }

  Map<String, Object?> toJson() => {
        'at': at.toIso8601String(),
        'kind': kind,
        'label': label,
        'verified': verified,
      };

  factory AlertLogEntry.fromJson(Map<String, Object?> json) {
    return AlertLogEntry(
      at: DateTime.tryParse('${json['at']}') ?? DateTime.now(),
      kind: '${json['kind'] ?? ''}',
      label: '${json['label'] ?? ''}',
      verified: json['verified'] is bool ? json['verified'] as bool : null,
    );
  }
}

class PressureSample {
  const PressureSample({required this.at, required this.hpa});

  final DateTime at;
  final double hpa;

  Map<String, Object?> toJson() => {
        'at': at.toIso8601String(),
        'hpa': hpa,
      };

  factory PressureSample.fromJson(Map<String, Object?> json) {
    return PressureSample(
      at: DateTime.tryParse('${json['at']}') ?? DateTime.now(),
      hpa: (json['hpa'] as num?)?.toDouble() ?? 0,
    );
  }
}

/// Lịch sử cảnh báo + mẫu áp suất trên máy (không phụ thuộc /history Firebase).
class StationLog {
  StationLog();

  static const _alertsKey = 'station_alert_log_v1';
  static const _pressureKey = 'station_pressure_log_v1';
  static const maxAlerts = 12;
  static const maxPressureHours = 2;
  static const minPressureGap = Duration(seconds: 25);

  final List<AlertLogEntry> alerts = [];
  final List<PressureSample> pressure = [];

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final rawAlerts = prefs.getString(_alertsKey);
    if (rawAlerts != null) {
      final list = jsonDecode(rawAlerts);
      if (list is List) {
        alerts
          ..clear()
          ..addAll(
            list
                .whereType<Map>()
                .map((e) => AlertLogEntry.fromJson(Map<String, Object?>.from(e))),
          );
      }
    }
    final rawPressure = prefs.getString(_pressureKey);
    if (rawPressure != null) {
      final list = jsonDecode(rawPressure);
      if (list is List) {
        pressure
          ..clear()
          ..addAll(
            list
                .whereType<Map>()
                .map((e) => PressureSample.fromJson(Map<String, Object?>.from(e))),
          );
      }
    }
    _trimPressure();
  }

  Future<void> _saveAlerts() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _alertsKey,
      jsonEncode(alerts.map((e) => e.toJson()).toList()),
    );
  }

  Future<void> _savePressure() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _pressureKey,
      jsonEncode(pressure.map((e) => e.toJson()).toList()),
    );
  }

  Future<void> addAlert({
    required String kind,
    required String label,
  }) async {
    final now = DateTime.now();
    // Tránh ghi trùng cùng loại trong 2 phút.
    if (alerts.isNotEmpty) {
      final last = alerts.first;
      if (last.kind == kind && now.difference(last.at).inSeconds < 120) {
        return;
      }
    }
    alerts.insert(
      0,
      AlertLogEntry(at: now, kind: kind, label: label),
    );
    while (alerts.length > maxAlerts) {
      alerts.removeLast();
    }
    await _saveAlerts();
  }

  /// Khi trời bắt đầu mưa, đánh dấu các cảnh báo sớm gần đây là đúng.
  Future<void> markRainVerified() async {
    final now = DateTime.now();
    var changed = false;
    for (var i = 0; i < alerts.length; i++) {
      final e = alerts[i];
      if (e.verified == true) continue;
      if (e.kind != 'pre_rain' && e.kind != 'pressure') continue;
      if (now.difference(e.at).inMinutes > 90) continue;
      alerts[i] = e.copyWith(verified: true);
      changed = true;
    }
    if (changed) await _saveAlerts();
  }

  Future<void> notePressure(double hpa, {required bool ok}) async {
    if (!ok) return;
    final now = DateTime.now();
    if (pressure.isNotEmpty &&
        now.difference(pressure.last.at) < minPressureGap) {
      return;
    }
    pressure.add(PressureSample(at: now, hpa: hpa));
    _trimPressure();
    await _savePressure();
  }

  void _trimPressure() {
    final cut = DateTime.now().subtract(const Duration(hours: maxPressureHours));
    pressure.removeWhere((s) => s.at.isBefore(cut));
  }

  List<PressureSample> get pressureWindow {
    final cut = DateTime.now().subtract(const Duration(hours: maxPressureHours));
    return pressure.where((s) => !s.at.isBefore(cut)).toList();
  }
}
