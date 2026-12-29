import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/triage_result.dart';

/// Uygulama genelinde kullanılan standart kullanıcı rolleri.
class UserRoles {
  UserRoles._();

  static const String citizen = 'Vatandaş';
  static const String engineer = 'İnşaat Mühendisi';
  static const String afad = 'AFAD / Saha Ekibi';

  static const List<String> all = [
    citizen,
    engineer,
    afad,
  ];

  /// Eski rol isimlerini (ör. `Arama Kurtarma`) yeni v3.0 karşılığına dönüştürür.
  static String normalize(String? raw) {
    final value = (raw ?? '').trim();
    final lower = value.toLowerCase();
    if (value == 'Arama Kurtarma' ||
        lower.contains('afad') ||
        lower.contains('arama') ||
        lower.contains('saha')) {
      return afad;
    }
    if (lower.contains('mühendis') || lower.contains('muhendis')) {
      return engineer;
    }
    if (lower.contains('vatandaş') || lower.contains('vatandas')) {
      return citizen;
    }
    return citizen;
  }
}

/// Yerel cihazda saklanan aktif kullanıcı oturum bilgisi.
class UserSession {
  const UserSession({
    required this.fullName,
    required this.email,
    required this.phone,
    required this.role,
    required this.isLoggedIn,
    this.accessToken,
    this.imoSicilNo,
  });

  final String fullName;
  final String email;
  final String phone;
  final String role;
  final bool isLoggedIn;
  final String? accessToken;
  final String? imoSicilNo;

  String get normalizedRole => UserRoles.normalize(role);
  bool get isCitizen => normalizedRole == UserRoles.citizen;
  bool get isEngineer => normalizedRole == UserRoles.engineer;
  bool get isAfad => normalizedRole == UserRoles.afad;

  factory UserSession.fromJson(Map<String, dynamic> json) {
    return UserSession(
      fullName: (json['full_name'] ?? '').toString(),
      email: (json['email'] ?? '').toString(),
      phone: (json['phone'] ?? '').toString(),
      role: UserRoles.normalize(json['role']?.toString()),
      isLoggedIn: json['is_logged_in'] == true,
      accessToken: json['access_token']?.toString(),
      imoSicilNo: json['imo_sicil_no']?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'full_name': fullName,
      'email': email,
      'phone': phone,
      'role': UserRoles.normalize(role),
      'is_logged_in': isLoggedIn,
      if (accessToken != null && accessToken!.isNotEmpty)
        'access_token': accessToken,
      if (imoSicilNo != null && imoSicilNo!.isNotEmpty)
        'imo_sicil_no': imoSicilNo,
    };
  }

  UserSession copyWith({
    String? fullName,
    String? email,
    String? phone,
    String? role,
    bool? isLoggedIn,
    String? accessToken,
    String? imoSicilNo,
  }) {
    return UserSession(
      fullName: fullName ?? this.fullName,
      email: email ?? this.email,
      phone: phone ?? this.phone,
      role: role ?? this.role,
      isLoggedIn: isLoggedIn ?? this.isLoggedIn,
      accessToken: accessToken ?? this.accessToken,
      imoSicilNo: imoSicilNo ?? this.imoSicilNo,
    );
  }
}

/// Giriş işleminin sonucunu (oturum veya hata mesajı) taşır.
class AuthAttemptResult {
  const AuthAttemptResult({
    this.session,
    this.errorMessage,
  });

  final UserSession? session;
  final String? errorMessage;

  bool get isSuccess => session != null && errorMessage == null;
}

/// Kullanıcı oturumunu ve denetim geçmişini yerelde saklayan servis.
class LocalStorageService {
  static const String _sessionKey = 'user_session';
  static const String _legacyAccountKey = 'registered_account';
  static const String _accountsKey = 'registered_accounts';
  static const String _historyKey = 'inspection_history';
  static const String _serverUrlKey = 'server_base_url';
  static const String _photoGuideHiddenKey = 'hide_photo_guide';
  static const String _citizenOnboardingKey = 'hide_citizen_onboarding';

  String _normalizeEmail(String email) => email.trim().toLowerCase();

  Future<List<Map<String, dynamic>>> _getRegisteredAccounts(
    SharedPreferences prefs,
  ) async {
    final accounts = <Map<String, dynamic>>[];
    final rawAccounts = prefs.getString(_accountsKey);
    if (rawAccounts != null && rawAccounts.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawAccounts);
        if (decoded is List) {
          accounts.addAll(decoded.whereType<Map<String, dynamic>>());
        }
      } catch (_) {
        // Bozuk liste verisini yoksay.
      }
    }

    // Önceki sürümde tek hesap olarak kaydedilen kullanıcıyı koru.
    final rawLegacy = prefs.getString(_legacyAccountKey);
    if (rawLegacy != null && rawLegacy.isNotEmpty) {
      try {
        final legacyDecoded = jsonDecode(rawLegacy);
        if (legacyDecoded is Map<String, dynamic>) {
          final legacyEmail =
              _normalizeEmail((legacyDecoded['email'] ?? '').toString());
          final exists = accounts.any(
            (acc) =>
                _normalizeEmail((acc['email'] ?? '').toString()) == legacyEmail,
          );
          if (legacyEmail.isNotEmpty && !exists) {
            accounts.add(legacyDecoded);
          }
        }
      } catch (_) {
        // Bozuk tekil kayıt verisini yoksay.
      }
    }

    return accounts;
  }

  /// Yeni kullanıcı kaydını kaydeder ve oturumu aktif eder.
  Future<AuthAttemptResult> registerUser({
    required String fullName,
    required String email,
    required String phone,
    required String role,
    required String password,
    String? imoSicilNo,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final normalizedEmail = _normalizeEmail(email);
    final normalizedRole = UserRoles.normalize(role);
    final cleanedImo = imoSicilNo?.trim();
    final accounts = await _getRegisteredAccounts(prefs);

    final alreadyExists = accounts.any(
      (acc) =>
          _normalizeEmail((acc['email'] ?? '').toString()) == normalizedEmail,
    );
    if (alreadyExists) {
      return const AuthAttemptResult(
        errorMessage: 'Bu e-posta adresi ile zaten bir hesap kayıtlı.',
      );
    }

    final accountData = {
      'full_name': fullName.trim(),
      'email': normalizedEmail,
      'phone': phone.trim(),
      'role': normalizedRole,
      'password': password,
      if (cleanedImo != null && cleanedImo.isNotEmpty)
        'imo_sicil_no': cleanedImo,
    };
    final updatedAccounts = [...accounts, accountData];
    await prefs.setString(_accountsKey, jsonEncode(updatedAccounts));

    final session = UserSession(
      fullName: fullName.trim(),
      email: normalizedEmail,
      phone: phone.trim(),
      role: normalizedRole,
      isLoggedIn: true,
      imoSicilNo:
          (cleanedImo != null && cleanedImo.isNotEmpty) ? cleanedImo : null,
    );
    await prefs.setString(_sessionKey, jsonEncode(session.toJson()));
    return AuthAttemptResult(session: session);
  }

  /// E-posta ve şifre ile yalnızca kayıtlı hesaplar için oturum açar.
  Future<AuthAttemptResult> login({
    required String email,
    required String password,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final normalizedEmail = _normalizeEmail(email);
    final accounts = await _getRegisteredAccounts(prefs);

    Map<String, dynamic>? matchedAccount;
    for (final account in accounts) {
      if (_normalizeEmail((account['email'] ?? '').toString()) ==
          normalizedEmail) {
        matchedAccount = account;
        break;
      }
    }

    if (matchedAccount == null) {
      return const AuthAttemptResult(
        errorMessage:
            'Bu e-posta adresiyle kayıtlı hesap bulunamadı. Lütfen önce kayıt olun.',
      );
    }

    final savedPassword = (matchedAccount['password'] ?? '').toString();
    if (savedPassword != password) {
      return const AuthAttemptResult(
        errorMessage: 'E-posta veya şifre hatalı.',
      );
    }

    final session = UserSession(
      fullName: (matchedAccount['full_name'] ?? '').toString(),
      email: normalizedEmail,
      phone: (matchedAccount['phone'] ?? '').toString(),
      role: UserRoles.normalize(matchedAccount['role']?.toString()),
      isLoggedIn: true,
      imoSicilNo: matchedAccount['imo_sicil_no']?.toString(),
    );
    await prefs.setString(_sessionKey, jsonEncode(session.toJson()));
    return AuthAttemptResult(session: session);
  }

  /// Aktif oturum varsa döndürür; yoksa `null` döner.
  Future<UserSession?> getActiveSession() async {
    final prefs = await SharedPreferences.getInstance();
    final rawSession = prefs.getString(_sessionKey);
    if (rawSession == null || rawSession.isEmpty) {
      return null;
    }

    try {
      final decoded = jsonDecode(rawSession);
      if (decoded is! Map<String, dynamic>) {
        return null;
      }
      final session = UserSession.fromJson(decoded);
      return session.isLoggedIn ? session : null;
    } catch (_) {
      return null;
    }
  }

  /// Aktif oturumu sonlandırır (kayıtlı hesap bilgisi korunur).
  Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_sessionKey);
  }

  /// Kayıtlı bina analiz geçmişini okur.
  Future<List<TriageResult>> getInspectionHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final rawHistory = prefs.getString(_historyKey);
    if (rawHistory == null || rawHistory.isEmpty) {
      return [];
    }

    try {
      final decoded = jsonDecode(rawHistory);
      if (decoded is! List) {
        return [];
      }
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(TriageResult.fromJson)
          .toList();
    } catch (_) {
      return [];
    }
  }

  /// Yeni bir analiz sonucunu geçmiş listesinin en başına ekler.
  Future<void> saveInspectionResult(TriageResult result) async {
    final prefs = await SharedPreferences.getInstance();
    final current = await getInspectionHistory();
    final updated = [
      result,
      ...current.where((item) => item.id != result.id),
    ];
    final encoded = jsonEncode(updated.map((item) => item.toJson()).toList());
    await prefs.setString(_historyKey, encoded);
  }

  /// Belirtilen kimliğe sahip analiz kaydını yerel geçmişten siler.
  Future<void> deleteInspectionResult(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final current = await getInspectionHistory();
    final updated = current.where((item) => item.id != id).toList();
    final encoded = jsonEncode(updated.map((item) => item.toJson()).toList());
    await prefs.setString(_historyKey, encoded);
  }

  /// Yerel geçmiş listesini güncel eşleştirilmiş listeyle değiştirir.
  Future<void> replaceInspectionHistory(List<TriageResult> items) async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(items.map((item) => item.toJson()).toList());
    await prefs.setString(_historyKey, encoded);
  }

  /// Aktif oturumu doğrudan kaydeder (sunucu giriş/kayıt sonrası).
  Future<void> saveActiveSession(UserSession session) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_sessionKey, jsonEncode(session.toJson()));
  }

  /// Sunucu hesabını çevrimdışı giriş yedeği olarak yerel listeye yansıtır.
  Future<void> mirrorRegisteredAccount({
    required UserSession session,
    required String password,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final normalizedEmail = _normalizeEmail(session.email);
    final accounts = await _getRegisteredAccounts(prefs);
    final filtered = accounts
        .where(
          (acc) =>
              _normalizeEmail((acc['email'] ?? '').toString()) !=
              normalizedEmail,
        )
        .toList();

    filtered.add({
      'full_name': session.fullName,
      'email': normalizedEmail,
      'phone': session.phone,
      'role': session.normalizedRole,
      'password': password,
      if (session.imoSicilNo != null && session.imoSicilNo!.isNotEmpty)
        'imo_sicil_no': session.imoSicilNo,
    });
    await prefs.setString(_accountsKey, jsonEncode(filtered));
  }

  /// Kayıtlı özel sunucu adresini okur (yoksa `null`).
  Future<String?> getServerBaseUrl() async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.getString(_serverUrlKey)?.trim();
    if (value == null || value.isEmpty) {
      return null;
    }
    return value;
  }

  /// Özel sunucu adresini kaydeder veya boşsa sıfırlar.
  Future<void> setServerBaseUrl(String? url) async {
    final prefs = await SharedPreferences.getInstance();
    var cleaned = (url ?? '').trim();
    while (cleaned.endsWith('/')) {
      cleaned = cleaned.substring(0, cleaned.length - 1);
    }
    if (cleaned.isEmpty) {
      await prefs.remove(_serverUrlKey);
    } else {
      await prefs.setString(_serverUrlKey, cleaned);
    }
  }

  /// Fotoğraf çekim rehberinin otomatik gösterilip gösterilmeyeceğini okur.
  Future<bool> shouldShowPhotoGuide() async {
    final prefs = await SharedPreferences.getInstance();
    final hidden = prefs.getBool(_photoGuideHiddenKey) ?? false;
    return !hidden;
  }

  /// Fotoğraf çekim rehberi "Bir daha gösterme" tercihini kaydeder.
  Future<void> setHidePhotoGuide(bool hide) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_photoGuideHiddenKey, hide);
  }

  /// Vatandaş "Nasıl Çalışır?" rehberinin otomatik gösterilip gösterilmeyeceğini okur.
  Future<bool> shouldShowCitizenOnboarding() async {
    final prefs = await SharedPreferences.getInstance();
    final hidden = prefs.getBool(_citizenOnboardingKey) ?? false;
    return !hidden;
  }

  /// Vatandaş "Nasıl Çalışır?" rehberi tercihini kaydeder.
  Future<void> setHideCitizenOnboarding(bool hide) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_citizenOnboardingKey, hide);
  }
}
