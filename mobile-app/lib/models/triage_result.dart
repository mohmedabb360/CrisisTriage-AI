/// 3 seçenekli akıllı hasar anketi cevabı.
enum SurveyAnswer {
  yes,
  no,
  unsure;

  String get apiValue {
    switch (this) {
      case SurveyAnswer.yes:
        return 'yes';
      case SurveyAnswer.no:
        return 'no';
      case SurveyAnswer.unsure:
        return 'unsure';
    }
  }

  String get labelTr {
    switch (this) {
      case SurveyAnswer.yes:
        return 'Evet';
      case SurveyAnswer.no:
        return 'Hayır';
      case SurveyAnswer.unsure:
        return 'Emin Değilim';
    }
  }

  static SurveyAnswer fromDynamic(dynamic raw, {bool fallbackBool = false}) {
    if (raw is SurveyAnswer) return raw;
    if (raw is bool) return raw ? SurveyAnswer.yes : SurveyAnswer.no;
    if (raw == null) return fallbackBool ? SurveyAnswer.yes : SurveyAnswer.no;

    final normalized = raw.toString().trim().toLowerCase();
    if (normalized == 'yes' ||
        normalized == 'evet' ||
        normalized == 'true' ||
        normalized == '1') {
      return SurveyAnswer.yes;
    }
    if (normalized == 'unsure' ||
        normalized == 'emin değilim' ||
        normalized == 'emin_degilim' ||
        normalized == 'emin degilim' ||
        normalized == 'unknown' ||
        normalized == 'maybe') {
      return SurveyAnswer.unsure;
    }
    return SurveyAnswer.no;
  }
}

/// Raporun iş akışı durum sabitleri (State Machine).
class WorkflowStatus {
  WorkflowStatus._();

  static const String pendingReview = 'PENDING_REVIEW';
  static const String engineerConfirmed = 'ENGINEER_CONFIRMED';
  static const String fieldInProgress = 'FIELD_IN_PROGRESS';
  static const String fieldCompleted = 'FIELD_COMPLETED';

  static String normalize(String? raw) {
    final value = (raw ?? '').trim().toUpperCase();
    switch (value) {
      case engineerConfirmed:
        return engineerConfirmed;
      case fieldInProgress:
        return fieldInProgress;
      case fieldCompleted:
        return fieldCompleted;
      case pendingReview:
      default:
        return pendingReview;
    }
  }

  static String labelTr(String? raw) {
    switch (normalize(raw)) {
      case engineerConfirmed:
        return 'Mühendis Onaylı';
      case fieldInProgress:
        return 'AFAD Yolda';
      case fieldCompleted:
        return 'Tamamlandı';
      case pendingReview:
      default:
        return 'Mühendis Bekliyor';
    }
  }
}

/// Yapay zekâ (YOLOv8) modelinin fotoğrafta tespit ettiği tekil hasar kaydı.
class AiDetection {
  const AiDetection({
    required this.damageType,
    required this.confidence,
    this.bbox,
    this.photoId,
    this.photoIndex,
  });

  final String damageType;
  final double confidence;

  /// Normalize edilmiş [x1, y1, x2, y2] koordinatları (0.0 - 1.0 arası).
  final List<double>? bbox;
  final String? photoId;
  final int? photoIndex;

  bool get hasValidBbox => bbox != null && bbox!.length == 4;

  /// Güven oranını 0-100 arası tam sayı yüzdeye çevirir.
  int get confidencePercent => (confidence * 100).round();

  factory AiDetection.fromJson(Map<String, dynamic> json) {
    final rawBbox = json['bbox'];
    List<double>? parsedBbox;
    if (rawBbox is List && rawBbox.length == 4) {
      final values = <double>[];
      var valid = true;
      for (final entry in rawBbox) {
        if (entry is num) {
          values.add(entry.toDouble());
        } else {
          valid = false;
          break;
        }
      }
      if (valid) {
        parsedBbox = values;
      }
    }

    return AiDetection(
      damageType: (json['damage_type'] ?? '').toString(),
      confidence: (json['confidence'] as num?)?.toDouble() ?? 0.0,
      bbox: parsedBbox,
      photoId: json['photo_id']?.toString(),
      photoIndex: (json['photo_index'] as num?)?.toInt(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'damage_type': damageType,
      'confidence': confidence,
      if (bbox != null) 'bbox': bbox,
      if (photoId != null) 'photo_id': photoId,
      if (photoIndex != null) 'photo_index': photoIndex,
    };
  }
}

/// Rapor içindeki tekil fotoğraf ve bu fotoğrafa ait YOLOv8 tespitleri.
class ReportPhoto {
  const ReportPhoto({
    required this.id,
    this.photoUrl,
    this.localPath,
    this.filename,
    this.photoType = 'Diğer',
    this.caption,
    this.width,
    this.height,
    this.worstSeverity = 'GREEN',
    this.detections = const [],
  });

  final String id;
  final String? photoUrl;
  final String? localPath;
  final String? filename;
  final String photoType;
  final String? caption;
  final int? width;
  final int? height;
  final String worstSeverity;
  final List<AiDetection> detections;

  factory ReportPhoto.fromJson(Map<String, dynamic> json) {
    final rawDetections = json['detections'];
    final parsedDetections = rawDetections is List
        ? rawDetections
            .whereType<Map<String, dynamic>>()
            .map(AiDetection.fromJson)
            .toList()
        : <AiDetection>[];

    return ReportPhoto(
      id: (json['id'] ?? '').toString(),
      photoUrl: json['photo_url']?.toString(),
      localPath: json['local_path']?.toString(),
      filename: json['filename']?.toString(),
      photoType: (json['photo_type'] ?? 'Diğer').toString(),
      caption: json['caption']?.toString(),
      width: (json['width'] as num?)?.toInt(),
      height: (json['height'] as num?)?.toInt(),
      worstSeverity: (json['worst_severity'] ?? 'GREEN').toString().toUpperCase(),
      detections: parsedDetections,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      if (photoUrl != null) 'photo_url': photoUrl,
      if (localPath != null) 'local_path': localPath,
      if (filename != null) 'filename': filename,
      'photo_type': photoType,
      if (caption != null) 'caption': caption,
      if (width != null) 'width': width,
      if (height != null) 'height': height,
      'worst_severity': worstSeverity,
      'detections': detections.map((d) => d.toJson()).toList(),
    };
  }

  ReportPhoto copyWith({
    String? id,
    String? photoUrl,
    String? localPath,
    String? filename,
    String? photoType,
    String? caption,
    int? width,
    int? height,
    String? worstSeverity,
    List<AiDetection>? detections,
  }) {
    return ReportPhoto(
      id: id ?? this.id,
      photoUrl: photoUrl ?? this.photoUrl,
      localPath: localPath ?? this.localPath,
      filename: filename ?? this.filename,
      photoType: photoType ?? this.photoType,
      caption: caption ?? this.caption,
      width: width ?? this.width,
      height: height ?? this.height,
      worstSeverity: worstSeverity ?? this.worstSeverity,
      detections: detections ?? this.detections,
    );
  }
}

/// Kullanıcının yanıtladığı 4 soruluk hızlı hasar anketi özeti (v2 bool + v3 3-seçenek uyumlu).
class SurveySummary {
  const SurveySummary({
    this.doorJammed = false,
    this.rebarVisible = false,
    this.xCracks = false,
    this.buildingTilted = false,
    this.doorJammedAnswer,
    this.rebarVisibleAnswer,
    this.xCracksAnswer,
    this.buildingTiltedAnswer,
  });

  final bool doorJammed;
  final bool rebarVisible;
  final bool xCracks;
  final bool buildingTilted;

  final SurveyAnswer? doorJammedAnswer;
  final SurveyAnswer? rebarVisibleAnswer;
  final SurveyAnswer? xCracksAnswer;
  final SurveyAnswer? buildingTiltedAnswer;

  SurveyAnswer get resolvedDoorJammed =>
      doorJammedAnswer ?? (doorJammed ? SurveyAnswer.yes : SurveyAnswer.no);
  SurveyAnswer get resolvedRebarVisible =>
      rebarVisibleAnswer ?? (rebarVisible ? SurveyAnswer.yes : SurveyAnswer.no);
  SurveyAnswer get resolvedXCracks =>
      xCracksAnswer ?? (xCracks ? SurveyAnswer.yes : SurveyAnswer.no);
  SurveyAnswer get resolvedBuildingTilted =>
      buildingTiltedAnswer ?? (buildingTilted ? SurveyAnswer.yes : SurveyAnswer.no);

  int get unsureCount {
    var count = 0;
    if (resolvedDoorJammed == SurveyAnswer.unsure) count++;
    if (resolvedRebarVisible == SurveyAnswer.unsure) count++;
    if (resolvedXCracks == SurveyAnswer.unsure) count++;
    if (resolvedBuildingTilted == SurveyAnswer.unsure) count++;
    return count;
  }

  factory SurveySummary.fromJson(Map<String, dynamic> json) {
    final doorBool = json['door_jammed'] == true;
    final rebarBool = json['rebar_visible'] == true;
    final xCracksBool = json['x_cracks'] == true;
    final tiltedBool = json['building_tilted'] == true;

    final doorAns = SurveyAnswer.fromDynamic(
      json['door_jammed_answer'] ?? json['door_jammed'],
      fallbackBool: doorBool,
    );
    final rebarAns = SurveyAnswer.fromDynamic(
      json['rebar_visible_answer'] ?? json['rebar_visible'],
      fallbackBool: rebarBool,
    );
    final xCracksAns = SurveyAnswer.fromDynamic(
      json['x_cracks_answer'] ?? json['x_cracks'],
      fallbackBool: xCracksBool,
    );
    final tiltedAns = SurveyAnswer.fromDynamic(
      json['building_tilted_answer'] ?? json['building_tilted'],
      fallbackBool: tiltedBool,
    );

    return SurveySummary(
      doorJammed: doorAns == SurveyAnswer.yes,
      rebarVisible: rebarAns == SurveyAnswer.yes,
      xCracks: xCracksAns == SurveyAnswer.yes,
      buildingTilted: tiltedAns == SurveyAnswer.yes,
      doorJammedAnswer: doorAns,
      rebarVisibleAnswer: rebarAns,
      xCracksAnswer: xCracksAns,
      buildingTiltedAnswer: tiltedAns,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'door_jammed': resolvedDoorJammed == SurveyAnswer.yes,
      'rebar_visible': resolvedRebarVisible == SurveyAnswer.yes,
      'x_cracks': resolvedXCracks == SurveyAnswer.yes,
      'building_tilted': resolvedBuildingTilted == SurveyAnswer.yes,
      'door_jammed_answer': resolvedDoorJammed.apiValue,
      'rebar_visible_answer': resolvedRebarVisible.apiValue,
      'x_cracks_answer': resolvedXCracks.apiValue,
      'building_tilted_answer': resolvedBuildingTilted.apiValue,
      'unsure_count': unsureCount,
    };
  }
}

/// `/analyze` uç noktasından dönen ve yerel/sunucu geçmişinde saklanan triyaj sonucu.
class TriageResult {
  const TriageResult({
    required this.id,
    required this.triageCode,
    required this.recommendation,
    required this.aiDetections,
    required this.surveySummary,
    required this.createdAt,
    this.imagePath,
    this.buildingLabel,
    this.imageWidth,
    this.imageHeight,
    this.latitude,
    this.longitude,
    this.aiTriageCode,
    this.finalTriageCode,
    this.workflowStatus = WorkflowStatus.pendingReview,
    this.photos = const [],
    this.floorCount,
    this.uavtCode,
    this.citizenName,
    this.citizenPhone,
    this.engineerId,
    this.engineerName,
    this.engineerImoNo,
    this.engineerNote,
    this.engineerSignatureMock,
    this.engineerReviewedAt,
    this.fieldTeamId,
    this.fieldTeamName,
    this.fieldNote,
    this.fieldUpdatedAt,
  });

  final String id;
  final String triageCode;
  final String recommendation;
  final List<AiDetection> aiDetections;
  final SurveySummary surveySummary;
  final DateTime createdAt;
  final String? imagePath;
  final String? buildingLabel;
  final int? imageWidth;
  final int? imageHeight;
  final double? latitude;
  final double? longitude;

  // v3.0 workflow & metadata fields
  final String? aiTriageCode;
  final String? finalTriageCode;
  final String workflowStatus;
  final List<ReportPhoto> photos;
  final int? floorCount;
  final String? uavtCode;
  final String? citizenName;
  final String? citizenPhone;
  final int? engineerId;
  final String? engineerName;
  final String? engineerImoNo;
  final String? engineerNote;
  final String? engineerSignatureMock;
  final DateTime? engineerReviewedAt;
  final int? fieldTeamId;
  final String? fieldTeamName;
  final String? fieldNote;
  final DateTime? fieldUpdatedAt;

  String get effectiveTriageCode {
    final finalCode = finalTriageCode?.trim().toUpperCase();
    if (finalCode != null && finalCode.isNotEmpty) return finalCode;
    final aiCode = aiTriageCode?.trim().toUpperCase();
    if (aiCode != null && aiCode.isNotEmpty) return aiCode;
    return triageCode.trim().toUpperCase();
  }

  String get resolvedAiTriageCode {
    final aiCode = aiTriageCode?.trim().toUpperCase();
    if (aiCode != null && aiCode.isNotEmpty) return aiCode;
    return triageCode.trim().toUpperCase();
  }

  String get workflowLabelTr => WorkflowStatus.labelTr(workflowStatus);

  bool get isPendingReview =>
      WorkflowStatus.normalize(workflowStatus) == WorkflowStatus.pendingReview;
  bool get isEngineerConfirmed =>
      WorkflowStatus.normalize(workflowStatus) ==
      WorkflowStatus.engineerConfirmed;
  bool get isFieldInProgress =>
      WorkflowStatus.normalize(workflowStatus) == WorkflowStatus.fieldInProgress;
  bool get isFieldCompleted =>
      WorkflowStatus.normalize(workflowStatus) == WorkflowStatus.fieldCompleted;
  bool get isVisibleToAfad => !isPendingReview;

  bool get isRed => effectiveTriageCode == 'RED';
  bool get isYellow => effectiveTriageCode == 'YELLOW';
  bool get isGreen => effectiveTriageCode == 'GREEN';
  bool get hasLocation => latitude != null && longitude != null;
  String? get googleMapsUrl => hasLocation
      ? 'https://maps.google.com/?q=${latitude!.toStringAsFixed(6)},${longitude!.toStringAsFixed(6)}'
      : null;

  String get displayTitle {
    final label = buildingLabel?.trim();
    if (label != null &&
        label.isNotEmpty &&
        !label.toLowerCase().startsWith('gps (')) {
      return label;
    }
    final suffix = id.length > 6 ? id.substring(id.length - 6) : id;
    return 'Bina Kaydı #$suffix';
  }

  factory TriageResult.fromJson(
    Map<String, dynamic> json, {
    String? imagePath,
    String? buildingLabel,
    double? latitude,
    double? longitude,
    List<ReportPhoto>? photosOverride,
  }) {
    final rawDetections = json['ai_detections'];
    final detections = rawDetections is List
        ? rawDetections
            .whereType<Map<String, dynamic>>()
            .map(AiDetection.fromJson)
            .toList()
        : <AiDetection>[];

    final rawPhotos = json['photos'];
    final parsedPhotos = photosOverride ??
        (rawPhotos is List
            ? rawPhotos
                .whereType<Map<String, dynamic>>()
                .map(ReportPhoto.fromJson)
                .toList()
            : <ReportPhoto>[]);

    final rawSurvey = json['survey_summary'];
    final survey = rawSurvey is Map<String, dynamic>
        ? SurveySummary.fromJson(rawSurvey)
        : const SurveySummary();

    final rawCreatedAt = json['created_at']?.toString();
    final parsedCreatedAt = rawCreatedAt != null
        ? (DateTime.tryParse(rawCreatedAt) ?? DateTime.now())
        : DateTime.now();

    final rawReviewedAt = json['engineer_reviewed_at']?.toString();
    final parsedReviewedAt =
        rawReviewedAt != null ? DateTime.tryParse(rawReviewedAt) : null;

    final rawFieldUpdatedAt = json['field_updated_at']?.toString();
    final parsedFieldUpdatedAt =
        rawFieldUpdatedAt != null ? DateTime.tryParse(rawFieldUpdatedAt) : null;

    final rawId = json['id']?.toString();
    final id = (rawId != null && rawId.isNotEmpty)
        ? rawId
        : parsedCreatedAt.microsecondsSinceEpoch.toString();

    final baseTriage =
        (json['triage_code'] ?? '').toString().trim().toUpperCase();
    final aiCodeRaw = json['ai_triage_code']?.toString().trim().toUpperCase();
    final finalCodeRaw =
        json['final_triage_code']?.toString().trim().toUpperCase();

    final effectiveCode =
        (finalCodeRaw != null && finalCodeRaw.isNotEmpty)
            ? finalCodeRaw
            : baseTriage;

    return TriageResult(
      id: id,
      triageCode: effectiveCode,
      aiTriageCode:
          (aiCodeRaw != null && aiCodeRaw.isNotEmpty) ? aiCodeRaw : baseTriage,
      finalTriageCode:
          (finalCodeRaw != null && finalCodeRaw.isNotEmpty) ? finalCodeRaw : null,
      workflowStatus: WorkflowStatus.normalize(json['workflow_status']?.toString()),
      recommendation: (json['recommendation'] ?? '').toString(),
      aiDetections: detections,
      photos: parsedPhotos,
      surveySummary: survey,
      createdAt: parsedCreatedAt,
      imagePath: imagePath ?? json['image_path']?.toString(),
      buildingLabel: buildingLabel ?? json['building_label']?.toString(),
      imageWidth: (json['image_width'] as num?)?.toInt(),
      imageHeight: (json['image_height'] as num?)?.toInt(),
      latitude: latitude ?? (json['latitude'] as num?)?.toDouble(),
      longitude: longitude ?? (json['longitude'] as num?)?.toDouble(),
      floorCount: (json['floor_count'] as num?)?.toInt(),
      uavtCode: json['uavt_code']?.toString(),
      citizenName: json['citizen_name']?.toString(),
      citizenPhone: json['citizen_phone']?.toString(),
      engineerId: (json['engineer_id'] as num?)?.toInt(),
      engineerName: json['engineer_name']?.toString(),
      engineerImoNo: json['engineer_imo_no']?.toString(),
      engineerNote: json['engineer_note']?.toString(),
      engineerSignatureMock: json['engineer_signature_mock']?.toString(),
      engineerReviewedAt: parsedReviewedAt,
      fieldTeamId: (json['field_team_id'] as num?)?.toInt(),
      fieldTeamName: json['field_team_name']?.toString(),
      fieldNote: json['field_note']?.toString(),
      fieldUpdatedAt: parsedFieldUpdatedAt,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'triage_code': effectiveTriageCode,
      'ai_triage_code': resolvedAiTriageCode,
      if (finalTriageCode != null) 'final_triage_code': finalTriageCode,
      'workflow_status': WorkflowStatus.normalize(workflowStatus),
      'recommendation': recommendation,
      'ai_detections': aiDetections.map((d) => d.toJson()).toList(),
      'photos': photos.map((p) => p.toJson()).toList(),
      'survey_summary': surveySummary.toJson(),
      'created_at': createdAt.toIso8601String(),
      'image_path': imagePath,
      'building_label': buildingLabel,
      if (imageWidth != null) 'image_width': imageWidth,
      if (imageHeight != null) 'image_height': imageHeight,
      if (latitude != null) 'latitude': latitude,
      if (longitude != null) 'longitude': longitude,
      if (floorCount != null) 'floor_count': floorCount,
      if (uavtCode != null) 'uavt_code': uavtCode,
      if (citizenName != null) 'citizen_name': citizenName,
      if (citizenPhone != null) 'citizen_phone': citizenPhone,
      if (engineerId != null) 'engineer_id': engineerId,
      if (engineerName != null) 'engineer_name': engineerName,
      if (engineerImoNo != null) 'engineer_imo_no': engineerImoNo,
      if (engineerNote != null) 'engineer_note': engineerNote,
      if (engineerSignatureMock != null)
        'engineer_signature_mock': engineerSignatureMock,
      if (engineerReviewedAt != null)
        'engineer_reviewed_at': engineerReviewedAt!.toIso8601String(),
      if (fieldTeamId != null) 'field_team_id': fieldTeamId,
      if (fieldTeamName != null) 'field_team_name': fieldTeamName,
      if (fieldNote != null) 'field_note': fieldNote,
      if (fieldUpdatedAt != null)
        'field_updated_at': fieldUpdatedAt!.toIso8601String(),
    };
  }

  TriageResult copyWith({
    String? id,
    String? triageCode,
    String? recommendation,
    List<AiDetection>? aiDetections,
    SurveySummary? surveySummary,
    DateTime? createdAt,
    String? imagePath,
    String? buildingLabel,
    int? imageWidth,
    int? imageHeight,
    double? latitude,
    double? longitude,
    String? aiTriageCode,
    String? finalTriageCode,
    String? workflowStatus,
    List<ReportPhoto>? photos,
    int? floorCount,
    String? uavtCode,
    String? citizenName,
    String? citizenPhone,
    int? engineerId,
    String? engineerName,
    String? engineerImoNo,
    String? engineerNote,
    String? engineerSignatureMock,
    DateTime? engineerReviewedAt,
    int? fieldTeamId,
    String? fieldTeamName,
    String? fieldNote,
    DateTime? fieldUpdatedAt,
  }) {
    return TriageResult(
      id: id ?? this.id,
      triageCode: triageCode ?? this.triageCode,
      recommendation: recommendation ?? this.recommendation,
      aiDetections: aiDetections ?? this.aiDetections,
      surveySummary: surveySummary ?? this.surveySummary,
      createdAt: createdAt ?? this.createdAt,
      imagePath: imagePath ?? this.imagePath,
      buildingLabel: buildingLabel ?? this.buildingLabel,
      imageWidth: imageWidth ?? this.imageWidth,
      imageHeight: imageHeight ?? this.imageHeight,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      aiTriageCode: aiTriageCode ?? this.aiTriageCode,
      finalTriageCode: finalTriageCode ?? this.finalTriageCode,
      workflowStatus: workflowStatus ?? this.workflowStatus,
      photos: photos ?? this.photos,
      floorCount: floorCount ?? this.floorCount,
      uavtCode: uavtCode ?? this.uavtCode,
      citizenName: citizenName ?? this.citizenName,
      citizenPhone: citizenPhone ?? this.citizenPhone,
      engineerId: engineerId ?? this.engineerId,
      engineerName: engineerName ?? this.engineerName,
      engineerImoNo: engineerImoNo ?? this.engineerImoNo,
      engineerNote: engineerNote ?? this.engineerNote,
      engineerSignatureMock:
          engineerSignatureMock ?? this.engineerSignatureMock,
      engineerReviewedAt: engineerReviewedAt ?? this.engineerReviewedAt,
      fieldTeamId: fieldTeamId ?? this.fieldTeamId,
      fieldTeamName: fieldTeamName ?? this.fieldTeamName,
      fieldNote: fieldNote ?? this.fieldNote,
      fieldUpdatedAt: fieldUpdatedAt ?? this.fieldUpdatedAt,
    );
  }
}
