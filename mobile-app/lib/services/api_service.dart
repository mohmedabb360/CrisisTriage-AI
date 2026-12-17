import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../models/triage_result.dart';
import 'local_storage_service.dart';

/// API istekleri sırasında oluşan kullanıcı dostu hatalar.
class ApiException implements Exception {
  const ApiException(
    this.message, {
    this.statusCode,
    this.originalError,
  });

  final String message;
  final int? statusCode;
  final Object? originalError;

  @override
  String toString() => message;
}

/// FastAPI backend (`backend/main.py`) ile iletişimi yöneten servis.
class ApiService {
  ApiService({
    String? baseUrl,
    this.timeout = const Duration(seconds: 60),
    http.Client? client,
  })  : _explicitBaseUrl = baseUrl,
        _client = client ?? http.Client();

  // Varsayılan canlı bulut sunucusu (Hugging Face Spaces - ZeroGPU).
  // Yerel test için Sunucu Ayarları'ndan http://127.0.0.1:8000 girilebilir.
  static const String defaultBaseUrl =
      'https://alsulibi-crisistriage-ai-api.hf.space';

  final String? _explicitBaseUrl;
  final Duration timeout;
  final http.Client _client;

  Future<String> resolveBaseUrl() async {
    final explicit = _explicitBaseUrl?.trim();
    if (explicit != null && explicit.isNotEmpty) {
      return _trimTrailingSlashes(explicit);
    }
    final saved = await LocalStorageService().getServerBaseUrl();
    if (saved != null && saved.isNotEmpty) {
      return _trimTrailingSlashes(saved);
    }
    return defaultBaseUrl;
  }

  String _trimTrailingSlashes(String value) {
    var result = value.trim();
    while (result.endsWith('/')) {
      result = result.substring(0, result.length - 1);
    }
    return result;
  }

  Future<Uri> _uri(String path) async {
    final base = await resolveBaseUrl();
    return Uri.parse('$base$path');
  }

  String _extractErrorDetail(http.Response response, String fallback) {
    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is Map<String, dynamic> && decoded['detail'] != null) {
        return decoded['detail'].toString();
      }
    } catch (_) {
      // Sunucudan JSON dışında hata gövdesi geldiyse varsayılanı döndür.
    }
    return fallback;
  }

  ApiException _mapNetworkError(Object error) {
    if (error is ApiException) return error;
    if (error is TimeoutException) {
      return ApiException(
        'Sunucu yanıt vermedi (zaman aşımı). Bağlantıyı kontrol edin.',
        originalError: error,
      );
    }
    if (error is SocketException) {
      return ApiException(
        'Sunucuya bağlanılamadı. Backend servisinin çalıştığından emin olun.',
        originalError: error,
      );
    }
    if (error is http.ClientException) {
      return ApiException(
        'Ağ isteği başarısız oldu. Lütfen bağlantınızı kontrol edin.',
        originalError: error,
      );
    }
    if (error is FormatException) {
      return ApiException(
        'Sunucu yanıtı çözümlenemedi.',
        originalError: error,
      );
    }
    return ApiException(
      'Beklenmeyen bir hata oluştu.',
      originalError: error,
    );
  }

  /// Sunucunun çevrimiçi olup olmadığını kontrol eder (`GET /health` veya `GET /`).
  Future<bool> checkServerHealth() async {
    try {
      final healthUri = await _uri('/health');
      final healthResp =
          await _client.get(healthUri).timeout(const Duration(seconds: 10));
      if (healthResp.statusCode == 200) {
        return true;
      }
    } catch (_) {
      // /health yoksa kök adresi dene (yerel geliştirme sunucusu uyumu).
    }

    try {
      final rootUri = await _uri('/');
      final rootResp =
          await _client.get(rootUri).timeout(const Duration(seconds: 10));
      return rootResp.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  /// Yeni kullanıcı kaydı yapar (`POST /auth/register`).
  Future<UserSession> register({
    required String fullName,
    required String email,
    required String phone,
    required String role,
    required String password,
  }) async {
    try {
      final uri = await _uri('/auth/register');
      final response = await _client
          .post(
            uri,
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'full_name': fullName.trim(),
              'email': email.trim().toLowerCase(),
              'phone': phone.trim(),
              'role': role,
              'password': password,
            }),
          )
          .timeout(const Duration(seconds: 12));

      if (response.statusCode != 200) {
        throw ApiException(
          _extractErrorDetail(
            response,
            'Kayıt oluşturulamadı (Kod: ${response.statusCode}).',
          ),
          statusCode: response.statusCode,
        );
      }

      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! Map<String, dynamic>) {
        throw const ApiException('Sunucudan geçersiz yanıt formatı alındı.');
      }

      final userMap = decoded['user'] as Map<String, dynamic>? ?? {};
      final token = decoded['access_token']?.toString();

      return UserSession(
        fullName: (userMap['full_name'] ?? fullName).toString(),
        email: (userMap['email'] ?? email).toString(),
        phone: (userMap['phone'] ?? phone).toString(),
        role: (userMap['role'] ?? role).toString(),
        isLoggedIn: true,
        accessToken: token,
      );
    } catch (e) {
      throw _mapNetworkError(e);
    }
  }

  /// E-posta ve şifre ile sunucudan oturum açar (`POST /auth/login`).
  Future<UserSession> login({
    required String email,
    required String password,
  }) async {
    try {
      final uri = await _uri('/auth/login');
      final response = await _client
          .post(
            uri,
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'email': email.trim().toLowerCase(),
              'password': password,
            }),
          )
          .timeout(const Duration(seconds: 12));

      if (response.statusCode != 200) {
        throw ApiException(
          _extractErrorDetail(
            response,
            'Giriş yapılamadı (Kod: ${response.statusCode}).',
          ),
          statusCode: response.statusCode,
        );
      }

      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! Map<String, dynamic>) {
        throw const ApiException('Sunucudan geçersiz yanıt formatı alındı.');
      }

      final userMap = decoded['user'] as Map<String, dynamic>? ?? {};
      final token = decoded['access_token']?.toString();

      return UserSession(
        fullName: (userMap['full_name'] ?? '').toString(),
        email: (userMap['email'] ?? email).toString(),
        phone: (userMap['phone'] ?? '').toString(),
        role: (userMap['role'] ?? 'İnşaat Mühendisi').toString(),
        isLoggedIn: true,
        accessToken: token,
      );
    } catch (e) {
      throw _mapNetworkError(e);
    }
  }

  /// Kullanıcının sunucudaki kayıtlı triyaj raporlarını getirir (`GET /reports`).
  Future<List<TriageResult>> fetchReports(String accessToken) async {
    try {
      final uri = await _uri('/reports');
      final response = await _client
          .get(
            uri,
            headers: {'Authorization': 'Bearer $accessToken'},
          )
          .timeout(const Duration(seconds: 12));

      if (response.statusCode != 200) {
        throw ApiException(
          _extractErrorDetail(
            response,
            'Raporlar alınamadı (Kod: ${response.statusCode}).',
          ),
          statusCode: response.statusCode,
        );
      }

      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! Map<String, dynamic>) {
        return [];
      }
      final rawList = decoded['reports'];
      if (rawList is! List) return [];
      return rawList
          .whereType<Map<String, dynamic>>()
          .map(TriageResult.fromJson)
          .toList();
    } catch (e) {
      throw _mapNetworkError(e);
    }
  }

  /// Bir analiz raporunu sunucu veritabanına kaydeder (`POST /reports`).
  Future<void> saveReport(TriageResult report, String accessToken) async {
    try {
      final uri = await _uri('/reports');
      final response = await _client
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $accessToken',
            },
            body: jsonEncode({
              'id': report.id,
              'triage_code': report.triageCode,
              'recommendation': report.recommendation,
              'ai_detections':
                  report.aiDetections.map((d) => d.toJson()).toList(),
              'survey_summary': report.surveySummary.toJson(),
              'created_at': report.createdAt.toIso8601String(),
              'building_label': report.buildingLabel,
              'latitude': report.latitude,
              'longitude': report.longitude,
              'image_width': report.imageWidth,
              'image_height': report.imageHeight,
            }),
          )
          .timeout(const Duration(seconds: 12));

      if (response.statusCode != 200) {
        throw ApiException(
          _extractErrorDetail(
            response,
            'Rapor sunucuya kaydedilemedi (Kod: ${response.statusCode}).',
          ),
          statusCode: response.statusCode,
        );
      }
    } catch (e) {
      throw _mapNetworkError(e);
    }
  }

  /// Bir analiz raporunu sunucu veritabanından siler (`DELETE /reports/{id}`).
  Future<void> deleteReport(String reportId, String accessToken) async {
    try {
      final uri = await _uri('/reports/$reportId');
      final response = await _client
          .delete(
            uri,
            headers: {'Authorization': 'Bearer $accessToken'},
          )
          .timeout(const Duration(seconds: 12));

      if (response.statusCode != 200 && response.statusCode != 404) {
        throw ApiException(
          _extractErrorDetail(
            response,
            'Rapor sunucudan silinemedi (Kod: ${response.statusCode}).',
          ),
          statusCode: response.statusCode,
        );
      }
    } catch (e) {
      throw _mapNetworkError(e);
    }
  }

  /// Fotoğrafı ve 4 soruluk anket yanıtlarını `/analyze` uç noktasına gönderir.
  Future<TriageResult> analyzeBuilding({
    required File imageFile,
    required bool doorJammed,
    required bool rebarVisible,
    required bool xCracks,
    required bool buildingTilted,
    String? buildingLabel,
    double? latitude,
    double? longitude,
    String? accessToken,
  }) async {
    try {
      final uri = await _uri('/analyze');
      final request = http.MultipartRequest('POST', uri);

      if (accessToken != null && accessToken.isNotEmpty) {
        request.headers['Authorization'] = 'Bearer $accessToken';
      }

      request.files.add(
        await http.MultipartFile.fromPath('image', imageFile.path),
      );

      request.fields['door_jammed'] = doorJammed.toString();
      request.fields['rebar_visible'] = rebarVisible.toString();
      request.fields['x_cracks'] = xCracks.toString();
      request.fields['building_tilted'] = buildingTilted.toString();
      if (buildingLabel != null && buildingLabel.trim().isNotEmpty) {
        request.fields['building_label'] = buildingLabel.trim();
      }
      if (latitude != null && longitude != null) {
        request.fields['latitude'] = latitude.toString();
        request.fields['longitude'] = longitude.toString();
      }

      final streamedResponse = await _client.send(request).timeout(timeout);
      final response = await http.Response.fromStream(streamedResponse);

      if (response.statusCode != 200) {
        throw ApiException(
          'Sunucu hatası oluştu (Kod: ${response.statusCode}).',
          statusCode: response.statusCode,
        );
      }

      final decodedBody = utf8.decode(response.bodyBytes);
      final jsonData = jsonDecode(decodedBody);
      if (jsonData is! Map<String, dynamic>) {
        throw const ApiException('Sunucudan geçersiz yanıt formatı alındı.');
      }

      return TriageResult.fromJson(
        jsonData,
        imagePath: imageFile.path,
        buildingLabel: buildingLabel,
        latitude: latitude,
        longitude: longitude,
      );
    } catch (e) {
      throw _mapNetworkError(e);
    }
  }
}
