import 'dart:io';
import 'dart:math' as math;

import 'package:image/image.dart' as img;
import 'package:tflite_flutter/tflite_flutter.dart';

import '../models/triage_result.dart';
import 'api_service.dart';

class _BoxCandidate {
  const _BoxCandidate({
    required this.classIndex,
    required this.className,
    required this.confidence,
    required this.x1,
    required this.y1,
    required this.x2,
    required this.y2,
  });

  final int classIndex;
  final String className;
  final double confidence;
  final double x1;
  final double y1;
  final double x2;
  final double y2;
}

/// Çevrimdışı (Edge) YOLOv8 TFLite çıkarım ve yerel triyaj servisi.
/// İnternet olmadığında `assets/models/best.tflite` modelini doğrudan cihazda çalıştırır.
class EdgeYoloService {
  EdgeYoloService._();

  static final EdgeYoloService instance = EdgeYoloService._();

  static const String _modelAsset = 'assets/models/best.tflite';
  static const int _inputSize = 640;
  static const double _confThreshold = 0.25;
  static const double _iouThreshold = 0.45;

  /// `ai-model/best.pt` modelinin birebir 16 sınıf etiketi.
  static const List<String> _classNames = [
    'Corrosion_Minor',
    'Corrosion_Moderate',
    'Corrosion_Severe',
    'Crack_Minor',
    'Crack_Moderate',
    'Crack_Severe',
    'Honeycomb_Minor',
    'Honeycomb_Moderate',
    'Honeycomb_Severe',
    'Normal',
    'Segregation_Minor',
    'Segregation_Moderate',
    'Segregation_Severe',
    'Spalling_Minor',
    'Spalling_Moderate',
    'Spalling_Severe',
  ];

  Interpreter? _interpreter;
  bool _initAttempted = false;

  Future<bool> _ensureLoaded() async {
    if (_interpreter != null) return true;
    if (_initAttempted) return false;
    _initAttempted = true;
    try {
      final options = InterpreterOptions()..threads = 4;
      _interpreter = await Interpreter.fromAsset(
        _modelAsset,
        options: options,
      );
      return true;
    } catch (_) {
      _interpreter = null;
      return false;
    }
  }

  int _severityRank(String code) {
    if (code == 'RED') return 2;
    if (code == 'YELLOW') return 1;
    return 0;
  }

  double _iou(_BoxCandidate a, _BoxCandidate b) {
    final interLeft = math.max(a.x1, b.x1);
    final interTop = math.max(a.y1, b.y1);
    final interRight = math.min(a.x2, b.x2);
    final interBottom = math.min(a.y2, b.y2);

    final interW = math.max(0.0, interRight - interLeft);
    final interH = math.max(0.0, interBottom - interTop);
    final interArea = interW * interH;
    if (interArea <= 0) return 0.0;

    final areaA = math.max(0.0, a.x2 - a.x1) * math.max(0.0, a.y2 - a.y1);
    final areaB = math.max(0.0, b.x2 - b.x1) * math.max(0.0, b.y2 - b.y1);
    final union = areaA + areaB - interArea;
    return union <= 0 ? 0.0 : interArea / union;
  }

  List<_BoxCandidate> _nonMaxSuppression(List<_BoxCandidate> candidates) {
    candidates.sort((a, b) => b.confidence.compareTo(a.confidence));
    final kept = <_BoxCandidate>[];
    for (final c in candidates) {
      var overlaps = false;
      for (final k in kept) {
        if (k.classIndex == c.classIndex && _iou(k, c) > _iouThreshold) {
          overlaps = true;
          break;
        }
      }
      if (!overlaps) kept.add(c);
    }
    return kept;
  }

  Future<({List<AiDetection> detections, int width, int height})>
      _runOnSingleFile(
    File file,
    String photoId,
    int photoIndex,
  ) async {
    final bytes = await file.readAsBytes();
    final decoded = img.decodeImage(bytes);
    if (decoded == null) {
      return (detections: <AiDetection>[], width: 0, height: 0);
    }
    final oriented = img.bakeOrientation(decoded);
    final origW = oriented.width;
    final origH = oriented.height;

    final loaded = await _ensureLoaded();
    if (!loaded || _interpreter == null) {
      return (detections: <AiDetection>[], width: origW, height: origH);
    }

    // Letterbox to 640x640 preserving aspect ratio
    final scale = math.min(_inputSize / origW, _inputSize / origH);
    final resizedW = math.max(1, (origW * scale).round());
    final resizedH = math.max(1, (origH * scale).round());
    final padX = (_inputSize - resizedW) ~/ 2;
    final padY = (_inputSize - resizedH) ~/ 2;

    final resized = img.copyResize(
      oriented,
      width: resizedW,
      height: resizedH,
      interpolation: img.Interpolation.linear,
    );

    final input = List.generate(
      1,
      (_) => List.generate(
        _inputSize,
        (_) => List.generate(
          _inputSize,
          (_) => List<double>.filled(3, 114.0 / 255.0),
        ),
      ),
    );

    for (var y = 0; y < resizedH; y++) {
      for (var x = 0; x < resizedW; x++) {
        final pixel = resized.getPixel(x, y);
        input[0][y + padY][x + padX][0] = pixel.r / 255.0;
        input[0][y + padY][x + padX][1] = pixel.g / 255.0;
        input[0][y + padY][x + padX][2] = pixel.b / 255.0;
      }
    }

    final outputTensor = _interpreter!.getOutputTensor(0);
    final outShape = outputTensor.shape;
    if (outShape.length != 3) {
      return (detections: <AiDetection>[], width: origW, height: origH);
    }

    final d1 = outShape[1];
    final d2 = outShape[2];
    final output = List.generate(
      1,
      (_) => List.generate(d1, (_) => List<double>.filled(d2, 0.0)),
    );

    _interpreter!.run(input, output);

    // Handle both [1, 20, 8400] (channels-first) and [1, 8400, 20] (anchors-first)
    final numChannels = 4 + _classNames.length;
    final channelsFirst = d1 == numChannels;
    final numAnchors = channelsFirst ? d2 : d1;

    double readVal(int channel, int anchor) =>
        channelsFirst ? output[0][channel][anchor] : output[0][anchor][channel];

    final candidates = <_BoxCandidate>[];
    for (var a = 0; a < numAnchors; a++) {
      var bestScore = 0.0;
      var bestClass = -1;
      for (var c = 0; c < _classNames.length; c++) {
        final score = readVal(4 + c, a);
        if (score > bestScore) {
          bestScore = score;
          bestClass = c;
        }
      }
      if (bestClass < 0 || bestScore < _confThreshold) continue;

      var cx = readVal(0, a);
      var cy = readVal(1, a);
      var bw = readVal(2, a);
      var bh = readVal(3, a);

      // Convert normalized 0..1 boxes to 640px canvas space if needed
      if (cx <= 2.0 && cy <= 2.0 && bw <= 2.0 && bh <= 2.0) {
        cx *= _inputSize;
        cy *= _inputSize;
        bw *= _inputSize;
        bh *= _inputSize;
      }

      final x1 = ((cx - bw / 2.0) - padX) / (origW * scale);
      final y1 = ((cy - bh / 2.0) - padY) / (origH * scale);
      final x2 = ((cx + bw / 2.0) - padX) / (origW * scale);
      final y2 = ((cy + bh / 2.0) - padY) / (origH * scale);

      final clampedX1 = x1.clamp(0.0, 1.0);
      final clampedY1 = y1.clamp(0.0, 1.0);
      final clampedX2 = x2.clamp(0.0, 1.0);
      final clampedY2 = y2.clamp(0.0, 1.0);
      if (clampedX2 <= clampedX1 || clampedY2 <= clampedY1) continue;

      candidates.add(
        _BoxCandidate(
          classIndex: bestClass,
          className: _classNames[bestClass],
          confidence: bestScore.clamp(0.0, 1.0),
          x1: clampedX1,
          y1: clampedY1,
          x2: clampedX2,
          y2: clampedY2,
        ),
      );
    }

    final kept = _nonMaxSuppression(candidates);
    final detections = kept
        .map(
          (k) => AiDetection(
            damageType: k.className,
            confidence: double.parse(k.confidence.toStringAsFixed(2)),
            bbox: [
              double.parse(k.x1.toStringAsFixed(4)),
              double.parse(k.y1.toStringAsFixed(4)),
              double.parse(k.x2.toStringAsFixed(4)),
              double.parse(k.y2.toStringAsFixed(4)),
            ],
            photoId: photoId,
            photoIndex: photoIndex,
          ),
        )
        .toList();

    return (detections: detections, width: origW, height: origH);
  }

  /// Fotoğrafları ve 3 seçenekli anketi tamamen cihaz üzerinde analiz eder.
  Future<TriageResult> analyzeOffline({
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
    String? citizenName,
    String? citizenPhone,
  }) async {
    final now = DateTime.now();
    final reportId = 'rpt-off-${now.microsecondsSinceEpoch}';
    final modelLoaded = await _ensureLoaded();

    final reportPhotos = <ReportPhoto>[];
    final allDetections = <AiDetection>[];
    var hasMajor = false;
    var hasModerate = false;
    int? primaryWidth;
    int? primaryHeight;

    for (var i = 0; i < photos.length; i++) {
      final item = photos[i];
      final photoId = '$reportId-p${i + 1}';

      List<AiDetection> photoDets = [];
      var w = 0;
      var h = 0;
      try {
        final inferred = await _runOnSingleFile(item.file, photoId, i);
        photoDets = inferred.detections;
        w = inferred.width;
        h = inferred.height;
      } catch (_) {
        photoDets = [];
      }

      if (primaryWidth == null && w > 0 && h > 0) {
        primaryWidth = w;
        primaryHeight = h;
      }

      var photoWorst = 'GREEN';
      for (final det in photoDets) {
        allDetections.add(det);
        final lower = det.damageType.toLowerCase();
        if (lower == 'normal') continue;
        if (lower.contains('major') || lower.contains('severe')) {
          hasMajor = true;
          if (_severityRank('RED') > _severityRank(photoWorst)) {
            photoWorst = 'RED';
          }
        } else if (lower.contains('moderate') || lower.contains('crack')) {
          hasModerate = true;
          if (_severityRank('YELLOW') > _severityRank(photoWorst)) {
            photoWorst = 'YELLOW';
          }
        }
      }

      reportPhotos.add(
        ReportPhoto(
          id: photoId,
          localPath: item.file.path,
          photoType: item.photoType,
          caption: item.caption,
          width: w > 0 ? w : null,
          height: h > 0 ? h : null,
          worstSeverity: photoWorst,
          detections: photoDets,
        ),
      );
    }

    final answers = [doorJammed, rebarVisible, xCracks, buildingTilted];
    final unsureCount = answers.where((a) => a == SurveyAnswer.unsure).length;
    final criticalYes =
        rebarVisible == SurveyAnswer.yes || buildingTilted == SurveyAnswer.yes;
    final supportYes =
        doorJammed == SurveyAnswer.yes || xCracks == SurveyAnswer.yes;

    late final String aiCode;
    if (hasMajor || criticalYes || (hasModerate && supportYes)) {
      aiCode = 'RED';
    } else if (hasModerate || supportYes || unsureCount >= 2) {
      aiCode = 'YELLOW';
    } else {
      aiCode = 'GREEN';
    }

    final engineTag = modelLoaded
        ? '[Çevrimdışı Cihaz İçi YOLOv8] '
        : '[Çevrimdışı Anket Değerlendirmesi] ';
    final recommendation = switch (aiCode) {
      'RED' =>
        '${engineTag}KIRMIZI KOD (Ön Değerlendirme): Kritik hasar riski! Binayı derhal terk edin ve 112\'yi arayın. İnternet gelince otomatik mühendise gönderilecektir.',
      'YELLOW' =>
        '${engineTag}SARI KOD (Ön Değerlendirme): Orta düzey hasar şüphesi veya belirsiz yanıtlar. Yetkili mühendis onayı beklenmelidir.',
      _ =>
        '${engineTag}YEŞİL KOD (Ön Değerlendirme): Kritik yapısal hasar tespit edilmedi. İnternet geldiğinde mühendis incelemesine iletilecektir.',
    };

    return TriageResult(
      id: reportId,
      triageCode: aiCode,
      aiTriageCode: aiCode,
      workflowStatus: WorkflowStatus.pendingReview,
      recommendation: recommendation,
      aiDetections: allDetections,
      photos: reportPhotos,
      surveySummary: SurveySummary(
        doorJammed: doorJammed == SurveyAnswer.yes,
        rebarVisible: rebarVisible == SurveyAnswer.yes,
        xCracks: xCracks == SurveyAnswer.yes,
        buildingTilted: buildingTilted == SurveyAnswer.yes,
        doorJammedAnswer: doorJammed,
        rebarVisibleAnswer: rebarVisible,
        xCracksAnswer: xCracks,
        buildingTiltedAnswer: buildingTilted,
      ),
      createdAt: now,
      imagePath: photos.first.file.path,
      imageWidth: primaryWidth,
      imageHeight: primaryHeight,
      buildingLabel: buildingLabel,
      floorCount: floorCount,
      uavtCode: uavtCode,
      latitude: latitude,
      longitude: longitude,
      citizenName: citizenName,
      citizenPhone: citizenPhone,
    );
  }
}
