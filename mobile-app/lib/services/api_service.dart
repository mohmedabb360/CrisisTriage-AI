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

/// Çoklu fotoğraf yükleme isteğinde tekil görsel + meta bilgi.
class PhotoUploadItem {
  const PhotoUploadItem({
    required this.file,
    this.photoType = 'Diğer',
    this.caption,
  });

  final File file;
  final String photoType;
  final String? caption;

  Map<String, dynamic> toMetadataJson() => {
        'photo_type': photoType,
        if (caption != null && caption!.trim().isNotEmpty)
          'caption': caption!.trim(),
      };
}

/// Sunucudan dönen hızlı demo hesap bilgisi.
class DemoAccountInfo {
  const DemoAccountInfo({
    required this.fullName,
    required this.email,
    required this.phone,
    required this.role,
    required this.password,
    this.imoSicilNo,
  });

  final String fullName;
  final String email;
  final String phone;
  final String role;
  final String password;
  final String? imoSicilNo;

  factory DemoAccountInfo.fromJson(Map<String, dynamic> json) {
    return DemoAccountInfo(
      fullName: (json['full_name'] ?? '').toString(),
      email: (json['email'] ?? '').toString(),
      phone: (json['phone'] ?? '').toString(),
      role: UserRoles.normalize(json['role']?.toString()),
      password: (json['password'] ?? '').toString(),
      imoSicilNo: json['imo_sicil_no']?.toString(),
    );
  }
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

  /// Göreli fotoğraf yollarını (`/uploads/...`) tam URL'ye çevirir.
  Future<String?> resolvePhotoUrl(String? photoUrl) async {
    final value = photoUrl?.trim();
    if (value == null || value.isEmpty) return null;
    if (value.startsWith('http://') || value.startsWith('https://')) {
      return value;
    }
    final base = await resolveBaseUrl();
    if (value.startsWith('/')) {
      return '$base$value';
    }
    return '$base/$value';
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

  /// Hızlı demo giriş hesaplarını getirir (`GET /auth/demo-accounts`).
  Future<List<DemoAccountInfo>> fetchDemoAccounts() async {
    try {
      final uri = await _uri('/auth/demo-accounts');
      final response =
          await _client.get(uri).timeout(const Duration(seconds: 12));
      if (response.statusCode != 200) {
        throw ApiException(
          _extractErrorDetail(
            response,
            'Demo hesapları alınamadı (Kod: ${response.statusCode}).',
          ),
          statusCode: response.statusCode,
        );
      }
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! Map<String, dynamic>) return [];
      final rawList = decoded['accounts'];
      if (rawList is! List) return [];
      return rawList
          .whereType<Map<String, dynamic>>()
          .map(DemoAccountInfo.fromJson)
          .toList();
    } catch (e) {
      throw _mapNetworkError(e);
    }
  }

  /// Yeni kullanıcı kaydı yapar (`POST /auth/register`).
  Future<UserSession> register({
    required String fullName,
    required String email,
    required String phone,
    required String role,
    required String password,
    String? imoSicilNo,
  }) async {
    try {
      final uri = await _uri('/auth/register');
      final normalizedRole = UserRoles.normalize(role);
      final cleanedImo = imoSicilNo?.trim();
      final response = await _client
          .post(
            uri,
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'full_name': fullName.trim(),
              'email': email.trim().toLowerCase(),
              'phone': phone.trim(),
              'role': normalizedRole,
              'password': password,
              if (cleanedImo != null && cleanedImo.isNotEmpty)
                'imo_sicil_no': cleanedImo,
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
        role: UserRoles.normalize((userMap['role'] ?? normalizedRole).toString()),
        isLoggedIn: true,
        accessToken: token,
        imoSicilNo: userMap['imo_sicil_no']?.toString() ?? cleanedImo,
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
        role: UserRoles.normalize(userMap['role']?.toString()),
        isLoggedIn: true,
        accessToken: token,
        imoSicilNo: userMap['imo_sicil_no']?.toString(),
      );
    } catch (e) {
      throw _mapNetworkError(e);
    }
  }

  /// Kullanıcının rolüne göre filtrelenmiş triyaj raporlarını getirir (`GET /reports`).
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
              'triage_code': report.effectiveTriageCode,
              'ai_triage_code': report.resolvedAiTriageCode,
              if (report.finalTriageCode != null)
                'final_triage_code': report.finalTriageCode,
              'workflow_status': WorkflowStatus.normalize(report.workflowStatus),
              'recommendation': report.recommendation,
              'ai_detections':
                  report.aiDetections.map((d) => d.toJson()).toList(),
              'photos': report.photos.map((p) => p.toJson()).toList(),
              'survey_summary': report.surveySummary.toJson(),
              'created_at': report.createdAt.toIso8601String(),
              'building_label': report.buildingLabel,
              'floor_count': report.floorCount,
              'uavt_code': report.uavtCode,
              'latitude': report.latitude,
              'longitude': report.longitude,
              'image_width': report.imageWidth,
              'image_height': report.imageHeight,
              'citizen_name': report.citizenName,
              'citizen_phone': report.citizenPhone,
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

  /// İnşaat Mühendisi onay kararını gönderir (`PATCH /reports/{id}/engineer-review`).
  Future<TriageResult> submitEngineerReview({
    required String reportId,
    required String finalTriageCode,
    required String engineerNote,
    required String accessToken,
    String? engineerSignatureMock,
  }) async {
    try {
      final uri = await _uri('/reports/$reportId/engineer-review');
      final response = await _client
          .patch(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $accessToken',
            },
            body: jsonEncode({
              'final_triage_code': finalTriageCode.trim().toUpperCase(),
              'engineer_note': engineerNote.trim(),
              if (engineerSignatureMock != null &&
                  engineerSignatureMock.trim().isNotEmpty)
                'engineer_signature_mock': engineerSignatureMock.trim(),
            }),
          )
          .timeout(const Duration(seconds: 15));

      if (response.statusCode != 200) {
        throw ApiException(
          _extractErrorDetail(
            response,
            'Mühendis onayı gönderilemedi (Kod: ${response.statusCode}).',
          ),
          statusCode: response.statusCode,
        );
      }

      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! Map<String, dynamic> ||
          decoded['report'] is! Map<String, dynamic>) {
        throw const ApiException('Sunucudan geçersiz yanıt formatı alındı.');
      }
      return TriageResult.fromJson(decoded['report'] as Map<String, dynamic>);
    } catch (e) {
      throw _mapNetworkError(e);
    }
  }

  /// AFAD saha ekibi görev durumunu günceller (`PATCH /reports/{id}/field-status`).
  Future<TriageResult> updateFieldStatus({
    required String reportId,
    required String workflowStatus,
    required String accessToken,
    String? fieldNote,
  }) async {
    try {
      final uri = await _uri('/reports/$reportId/field-status');
      final response = await _client
          .patch(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $accessToken',
            },
            body: jsonEncode({
              'workflow_status': workflowStatus.trim().toUpperCase(),
              if (fieldNote != null) 'field_note': fieldNote.trim(),
            }),
          )
          .timeout(const Duration(seconds: 15));

      if (response.statusCode != 200) {
        throw ApiException(
          _extractErrorDetail(
            response,
            'Saha durumu güncellenemedi (Kod: ${response.statusCode}).',
          ),
          statusCode: response.statusCode,
        );
      }

      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! Map<String, dynamic> ||
          decoded['report'] is! Map<String, dynamic>) {
        throw const ApiException('Sunucudan geçersiz yanıt formatı alındı.');
      }
      return TriageResult.fromJson(decoded['report'] as Map<String, dynamic>);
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

  /// Çoklu fotoğraf ve 3 seçenekli anket yanıtlarını `/analyze` uç noktasına gönderir.
  Future<TriageResult> analyzeBuildingMulti({
    required List<PhotoUploadItem> photos,
    required SurveyAnswer doorJammed,
    required SurveyAnswer rebarVisible,
    required SurveyAnswer xCracks,
    required SurveyAnswer buildingTilted,
    String? buildingLabel,
    int? floorCount,
    String? uavtCode,
    double? latitude,
    double? longitude,
    String? accessToken,
  }) async {
    if (photos.isEmpty) {
      throw const ApiException('Analiz için en az bir fotoğraf eklemelisiniz.');
    }

    try {
      final uri = await _uri('/analyze');
      final request = http.MultipartRequest('POST', uri);

      if (accessToken != null && accessToken.isNotEmpty) {
        request.headers['Authorization'] = 'Bearer $accessToken';
      }

      for (final item in photos) {
        request.files.add(
          await http.MultipartFile.fromPath('images', item.file.path),
        );
      }

      request.fields['photo_metadata'] = jsonEncode(
        photos.map((p) => p.toMetadataJson()).toList(),
      );
      request.fields['door_jammed'] = doorJammed.apiValue;
      request.fields['rebar_visible'] = rebarVisible.apiValue;
      request.fields['x_cracks'] = xCracks.apiValue;
      request.fields['building_tilted'] = buildingTilted.apiValue;

      if (buildingLabel != null && buildingLabel.trim().isNotEmpty) {
        request.fields['building_label'] = buildingLabel.trim();
      }
      if (floorCount != null && floorCount > 0) {
        request.fields['floor_count'] = floorCount.toString();
      }
      if (uavtCode != null && uavtCode.trim().isNotEmpty) {
        request.fields['uavt_code'] = uavtCode.trim();
      }
      if (latitude != null && longitude != null) {
        request.fields['latitude'] = latitude.toString();
        request.fields['longitude'] = longitude.toString();
      }

      final streamedResponse = await _client.send(request).timeout(timeout);
      final response = await http.Response.fromStream(streamedResponse);

      if (response.statusCode != 200) {
        throw ApiException(
          _extractErrorDetail(
            response,
            'Sunucu hatası oluştu (Kod: ${response.statusCode}).',
          ),
          statusCode: response.statusCode,
        );
      }

      final decodedBody = utf8.decode(response.bodyBytes);
      final jsonData = jsonDecode(decodedBody);
      if (jsonData is! Map<String, dynamic>) {
        throw const ApiException('Sunucudan geçersiz yanıt formatı alındı.');
      }

      final rawPhotos = jsonData['photos'];
      List<ReportPhoto>? enrichedPhotos;
      if (rawPhotos is List) {
        enrichedPhotos = <ReportPhoto>[];
        for (var i = 0; i < rawPhotos.length; i++) {
          final entry = rawPhotos[i];
          if (entry is Map<String, dynamic>) {
            final parsed = ReportPhoto.fromJson(entry);
            enrichedPhotos.add(
              i < photos.length
                  ? parsed.copyWith(localPath: photos[i].file.path)
                  : parsed,
            );
          }
        }
      }

      return TriageResult.fromJson(
        jsonData,
        imagePath: photos.first.file.path,
        buildingLabel: buildingLabel,
        latitude: latitude,
        longitude: longitude,
        photosOverride: enrichedPhotos,
      );
    } catch (e) {
      throw _mapNetworkError(e);
    }
  }

  /// Geriye dönük uyumlu tekil fotoğraf analiz metodu (`POST /analyze`).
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
  }) {
    return analyzeBuildingMulti(
      photos: [PhotoUploadItem(file: imageFile, photoType: 'Diğer')],
      doorJammed: doorJammed ? SurveyAnswer.yes : SurveyAnswer.no,
      rebarVisible: rebarVisible ? SurveyAnswer.yes : SurveyAnswer.no,
      xCracks: xCracks ? SurveyAnswer.yes : SurveyAnswer.no,
      buildingTilted: buildingTilted ? SurveyAnswer.yes : SurveyAnswer.no,
      buildingLabel: buildingLabel,
      latitude: latitude,
      longitude: longitude,
      accessToken: accessToken,
    );
  }

  /// Kullanıcının bildirim listesini getirir (`GET /notifications`).
  Future<List<AppNotification>> fetchNotifications(String accessToken) async {
    try {
      final uri = await _uri('/notifications');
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
            'Bildirimler alınamadı (Kod: ${response.statusCode}).',
          ),
          statusCode: response.statusCode,
        );
      }

      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! Map<String, dynamic> ||
          decoded['notifications'] is! List) {
        return const [];
      }

      final items = <AppNotification>[];
      for (final raw in decoded['notifications'] as List) {
        if (raw is Map<String, dynamic>) {
          items.add(AppNotification.fromJson(raw));
        }
      }
      return items;
    } catch (e) {
      throw _mapNetworkError(e);
    }
  }

  /// Tek bir bildirimi okundu olarak işaretler (`PATCH /notifications/{id}/read`).
  Future<void> markNotificationRead(int id, String accessToken) async {
    try {
      final uri = await _uri('/notifications/$id/read');
      final response = await _client
          .patch(
            uri,
            headers: {'Authorization': 'Bearer $accessToken'},
          )
          .timeout(const Duration(seconds: 10));

      if (response.statusCode != 200) {
        throw ApiException(
          _extractErrorDetail(
            response,
            'Bildirim güncellenemedi (Kod: ${response.statusCode}).',
          ),
          statusCode: response.statusCode,
        );
      }
    } catch (e) {
      throw _mapNetworkError(e);
    }
  }

  /// Tüm bildirimleri okundu olarak işaretler (`POST /notifications/read-all`).
  Future<void> markAllNotificationsRead(String accessToken) async {
    try {
      final uri = await _uri('/notifications/read-all');
      final response = await _client
          .post(
            uri,
            headers: {'Authorization': 'Bearer $accessToken'},
          )
          .timeout(const Duration(seconds: 10));

      if (response.statusCode != 200) {
        throw ApiException(
          _extractErrorDetail(
            response,
            'Bildirimler güncellenemedi (Kod: ${response.statusCode}).',
          ),
          statusCode: response.statusCode,
        );
      }
    } catch (e) {
      throw _mapNetworkError(e);
    }
  }

  /// Firebase Cloud Messaging cihaz belirtecini kaydeder (`POST /notifications/fcm-token`).
  Future<void> registerFcmToken(
    String fcmToken,
    String accessToken, {
    String platform = 'android',
  }) async {
    try {
      final uri = await _uri('/notifications/fcm-token');
      final response = await _client
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $accessToken',
            },
            body: jsonEncode({
              'token': fcmToken,
              'platform': platform,
            }),
          )
          .timeout(const Duration(seconds: 10));

      if (response.statusCode != 200) {
        throw ApiException(
          _extractErrorDetail(
            response,
            'Bildirim belirteci kaydedilemedi (Kod: ${response.statusCode}).',
          ),
          statusCode: response.statusCode,
        );
      }
    } catch (e) {
      throw _mapNetworkError(e);
    }
  }
}

/// Sunucudan gelen kullanıcı bildirimi modeli.
class AppNotification {
  const AppNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.severity,
    this.reportId,
    required this.isRead,
    required this.createdAt,
  });

  final int id;
  final String title;
  final String body;
  final String severity;
  final String? reportId;
  final bool isRead;
  final DateTime createdAt;

  factory AppNotification.fromJson(Map<String, dynamic> json) {
    final rawRead = json['is_read'];
    final parsedRead =
        rawRead is bool ? rawRead : (rawRead == 1 || rawRead == '1');
    final rawDate = json['created_at']?.toString();

    return AppNotification(
      id: (json['id'] as num?)?.toInt() ?? 0,
      title: json['title']?.toString() ?? 'Bildirim',
      body: json['body']?.toString() ?? '',
      severity: (json['severity']?.toString() ?? 'INFO').toUpperCase(),
      reportId: json['report_id']?.toString(),
      isRead: parsedRead,
      createdAt:
          (rawDate != null ? DateTime.tryParse(rawDate)?.toLocal() : null) ??
              DateTime.now(),
    );
  }

  AppNotification copyWith({bool? isRead}) {
    return AppNotification(
      id: id,
      title: title,
      body: body,
      severity: severity,
      reportId: reportId,
      isRead: isRead ?? this.isRead,
      createdAt: createdAt,
    );
  }
}
