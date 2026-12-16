/// Yapay zekâ (YOLOv8) modelinin fotoğrafta tespit ettiği tekil hasar kaydı.
class AiDetection {
  const AiDetection({
    required this.damageType,
    required this.confidence,
  });

  final String damageType;
  final double confidence;

  /// Güven oranını 0-100 arası tam sayı yüzdeye çevirir.
  int get confidencePercent => (confidence * 100).round();

  factory AiDetection.fromJson(Map<String, dynamic> json) {
    return AiDetection(
      damageType: (json['damage_type'] ?? '').toString(),
      confidence: (json['confidence'] as num?)?.toDouble() ?? 0.0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'damage_type': damageType,
      'confidence': confidence,
    };
  }
}

/// Kullanıcının yanıtladığı 4 soruluk hızlı hasar anketi özeti.
class SurveySummary {
  const SurveySummary({
    this.doorJammed = false,
    this.rebarVisible = false,
    this.xCracks = false,
    this.buildingTilted = false,
  });

  final bool doorJammed;
  final bool rebarVisible;
  final bool xCracks;
  final bool buildingTilted;

  factory SurveySummary.fromJson(Map<String, dynamic> json) {
    return SurveySummary(
      doorJammed: json['door_jammed'] == true,
      rebarVisible: json['rebar_visible'] == true,
      xCracks: json['x_cracks'] == true,
      buildingTilted: json['building_tilted'] == true,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'door_jammed': doorJammed,
      'rebar_visible': rebarVisible,
      'x_cracks': xCracks,
      'building_tilted': buildingTilted,
    };
  }
}

/// `/analyze` uç noktasından dönen ve yerel geçmişte saklanan triyaj sonucu.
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
  });

  final String id;
  final String triageCode;
  final String recommendation;
  final List<AiDetection> aiDetections;
  final SurveySummary surveySummary;
  final DateTime createdAt;
  final String? imagePath;
  final String? buildingLabel;

  bool get isRed => triageCode == 'RED';
  bool get isYellow => triageCode == 'YELLOW';
  bool get isGreen => triageCode == 'GREEN';

  factory TriageResult.fromJson(
    Map<String, dynamic> json, {
    String? imagePath,
    String? buildingLabel,
  }) {
    final rawDetections = json['ai_detections'];
    final detections = rawDetections is List
        ? rawDetections
            .whereType<Map<String, dynamic>>()
            .map(AiDetection.fromJson)
            .toList()
        : <AiDetection>[];

    final rawSurvey = json['survey_summary'];
    final survey = rawSurvey is Map<String, dynamic>
        ? SurveySummary.fromJson(rawSurvey)
        : const SurveySummary();

    final rawCreatedAt = json['created_at']?.toString();
    final parsedCreatedAt = rawCreatedAt != null
        ? (DateTime.tryParse(rawCreatedAt) ?? DateTime.now())
        : DateTime.now();

    final rawId = json['id']?.toString();
    final id = (rawId != null && rawId.isNotEmpty)
        ? rawId
        : parsedCreatedAt.microsecondsSinceEpoch.toString();

    return TriageResult(
      id: id,
      triageCode: (json['triage_code'] ?? '').toString().trim().toUpperCase(),
      recommendation: (json['recommendation'] ?? '').toString(),
      aiDetections: detections,
      surveySummary: survey,
      createdAt: parsedCreatedAt,
      imagePath: imagePath ?? json['image_path']?.toString(),
      buildingLabel: buildingLabel ?? json['building_label']?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'triage_code': triageCode,
      'recommendation': recommendation,
      'ai_detections': aiDetections.map((d) => d.toJson()).toList(),
      'survey_summary': surveySummary.toJson(),
      'created_at': createdAt.toIso8601String(),
      'image_path': imagePath,
      'building_label': buildingLabel,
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
    );
  }
}
