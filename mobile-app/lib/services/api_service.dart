import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../models/triage_result.dart';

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
    this.baseUrl = defaultBaseUrl,
    this.timeout = const Duration(seconds: 30),
    http.Client? client,
  }) : _client = client ?? http.Client();

  // USB üzerinden gerçek telefon testi (adb reverse tcp:8000 tcp:8000) ve
  // Windows masaüstü testi için varsayılan yerel adres: http://127.0.0.1:8000
  // Android emülatör için: http://10.0.2.2:8000
  static const String defaultBaseUrl = 'http://127.0.0.1:8000';

  final String baseUrl;
  final Duration timeout;
  final http.Client _client;

  Uri _uri(String path) {
    final normalizedBase =
        baseUrl.endsWith('/') ? baseUrl.substring(0, baseUrl.length - 1) : baseUrl;
    return Uri.parse('$normalizedBase$path');
  }

  /// Sunucunun çevrimiçi olup olmadığını kontrol eder (`GET /`).
  Future<bool> checkServerHealth() async {
    try {
      final response = await _client
          .get(_uri('/'))
          .timeout(const Duration(seconds: 5));
      return response.statusCode == 200;
    } catch (_) {
      return false;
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
  }) async {
    try {
      final request = http.MultipartRequest('POST', _uri('/analyze'));

      request.files.add(
        await http.MultipartFile.fromPath('image', imageFile.path),
      );

      request.fields['door_jammed'] = doorJammed.toString();
      request.fields['rebar_visible'] = rebarVisible.toString();
      request.fields['x_cracks'] = xCracks.toString();
      request.fields['building_tilted'] = buildingTilted.toString();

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
    } on ApiException {
      rethrow;
    } on TimeoutException catch (e) {
      throw ApiException(
        'Sunucu yanıt vermedi (zaman aşımı). Bağlantıyı kontrol edin.',
        originalError: e,
      );
    } on SocketException catch (e) {
      throw ApiException(
        'Sunucuya bağlanılamadı. Backend servisinin çalıştığından ve aynı ağda olduğunuzdan emin olun.',
        originalError: e,
      );
    } on http.ClientException catch (e) {
      throw ApiException(
        'Ağ isteği başarısız oldu. Lütfen bağlantınızı kontrol edin.',
        originalError: e,
      );
    } on FormatException catch (e) {
      throw ApiException(
        'Sunucu yanıtı çözümlenemedi.',
        originalError: e,
      );
    } catch (e) {
      throw ApiException(
        'Beklenmeyen bir hata oluştu.',
        originalError: e,
      );
    }
  }
}
