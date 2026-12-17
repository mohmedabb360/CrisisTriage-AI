/// Yapay zekâ (YOLOv8) modelinin fotoğrafta tespit ettiği tekil hasar kaydı.
class AiDetection {
  const AiDetection({
    required this.damageType,
    required this.confidence,
    this.bbox,
  });

  final String damageType;
  final double confidence;

  /// Normalize edilmiş [x1, y1, x2, y2] koordinatları (0.0 - 1.0 arası).
  final List<double>? bbox;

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
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'damage_type': damageType,
      'confidence': confidence,
      if (bbox != null) 'bbox': bbox,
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
    this.imageWidth,
    this.imageHeight,
    this.latitude,
    this.longitude,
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

  bool get isRed => triageCode == 'RED';
  bool get isYellow => triageCode == 'YELLOW';
  bool get isGreen => triageCode == 'GREEN';
  bool get hasLocation => latitude != null && longitude != null;
  String? get googleMapsUrl => hasLocation
      ? 'https://maps.google.com/?q=${latitude!.toStringAsFixed(6)},${longitude!.toStringAsFixed(6)}'
      : null;

  factory TriageResult.fromJson(
    Map<String, dynamic> json, {
    String? imagePath,
    String? buildingLabel,
    double? latitude,
    double? longitude,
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
      imageWidth: (json['image_width'] as num?)?.toInt(),
      imageHeight: (json['image_height'] as num?)?.toInt(),
      latitude: latitude ?? (json['latitude'] as num?)?.toDouble(),
      longitude: longitude ?? (json['longitude'] as num?)?.toDouble(),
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
      if (imageWidth != null) 'image_width': imageWidth,
      if (imageHeight != null) 'image_height': imageHeight,
      if (latitude != null) 'latitude': latitude,
      if (longitude != null) 'longitude': longitude,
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
    );
  }
}
