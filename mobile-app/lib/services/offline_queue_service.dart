import 'dart:async';
import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/triage_result.dart';
import 'api_service.dart';

/// İnternet bağlantısı yokken kaydedilen raporları kuyrukta tutup
/// bağlantı geldiğinde otomatik olarak sunucuya gönderen servis.
class OfflineQueueService {
  OfflineQueueService({
    Connectivity? connectivity,
    ApiService? apiService,
  })  : _connectivity = connectivity ?? Connectivity(),
        _apiService = apiService ?? ApiService();

  static const String _queueKey = 'offline_report_queue';

  final Connectivity _connectivity;
  final ApiService _apiService;

  bool _hasConnection(List<ConnectivityResult> results) {
    return results.any((item) => item != ConnectivityResult.none);
  }

  /// Cihazda aktif ağ bağlantısı olup olmadığını döndürür.
  Future<bool> isOnline() async {
    try {
      final results = await _connectivity.checkConnectivity();
      return _hasConnection(results);
    } catch (_) {
      return false;
    }
  }

  /// Bağlantı durumu değişimlerini `bool` (online/offline) akışı olarak yayınlar.
  Stream<bool> get onConnectivityChanged =>
      _connectivity.onConnectivityChanged.map(_hasConnection);

  /// Gönderilmeyi bekleyen rapor listesini döndürür.
  Future<List<TriageResult>> getPendingReports() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_queueKey);
    if (raw == null || raw.isEmpty) return [];

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(TriageResult.fromJson)
          .toList();
    } catch (_) {
      return [];
    }
  }

  /// Kuyrukta bekleyen rapor sayısını döndürür.
  Future<int> getPendingCount() async {
    final list = await getPendingReports();
    return list.length;
  }

  /// Raporu çevrimdışı gönderim kuyruğuna ekler (kimliğe göre tekilleştirir).
  Future<void> enqueueReport(TriageResult report) async {
    final prefs = await SharedPreferences.getInstance();
    final current = await getPendingReports();
    final updated = [
      report,
      ...current.where((item) => item.id != report.id),
    ];
    await prefs.setString(
      _queueKey,
      jsonEncode(updated.map((r) => r.toJson()).toList()),
    );
  }

  /// Başarıyla senkronize edilen raporu kuyruktan kaldırır.
  Future<void> removeFromQueue(String reportId) async {
    final prefs = await SharedPreferences.getInstance();
    final current = await getPendingReports();
    final updated = current.where((item) => item.id != reportId).toList();
    await prefs.setString(
      _queueKey,
      jsonEncode(updated.map((r) => r.toJson()).toList()),
    );
  }

  /// Kuyruktaki raporları sunucuya gönderir ve gönderilen adet sayısını döndürür.
  Future<int> syncPendingReports(String accessToken) async {
    if (accessToken.trim().isEmpty) return 0;
    final online = await isOnline();
    if (!online) return 0;

    final pending = await getPendingReports();
    if (pending.isEmpty) return 0;

    var syncedCount = 0;
    for (final report in pending) {
      try {
        await _apiService.saveReport(report, accessToken);
        await removeFromQueue(report.id);
        syncedCount++;
      } catch (_) {
        // Başarısız olan kayıt bir sonraki deneme için kuyrukta kalır.
      }
    }
    return syncedCount;
  }
}
