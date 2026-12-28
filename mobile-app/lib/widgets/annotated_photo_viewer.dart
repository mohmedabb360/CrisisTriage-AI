import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../models/triage_result.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';

/// Yerel veya sunucu kaynaklı fotoğrafı YOLOv8 tespit kutuları ile birlikte çizen tuval.
class AnnotatedPhotoCanvas extends StatelessWidget {
  const AnnotatedPhotoCanvas({
    super.key,
    this.localPath,
    this.networkUrl,
    required this.detections,
    this.imageWidth,
    this.imageHeight,
    required this.showBoxes,
    this.highContrast = false,
  });

  final String? localPath;
  final String? networkUrl;
  final List<AiDetection> detections;
  final int? imageWidth;
  final int? imageHeight;
  final bool showBoxes;
  final bool highContrast;

  static const List<double> _highContrastMatrix = <double>[
    1.35, 0, 0, 0, -35, //
    0, 1.35, 0, 0, -35, //
    0, 0, 1.35, 0, -35, //
    0, 0, 0, 1, 0, //
  ];

  Widget _buildImage() {
    final hasLocalFile =
        localPath != null && localPath!.isNotEmpty && File(localPath!).existsSync();
    if (hasLocalFile) {
      return Image.file(
        File(localPath!),
        fit: BoxFit.contain,
        width: double.infinity,
        height: double.infinity,
      );
    }

    final hasNetwork = networkUrl != null && networkUrl!.trim().isNotEmpty;
    if (hasNetwork) {
      return FutureBuilder<String?>(
        future: ApiService().resolvePhotoUrl(networkUrl),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(color: Colors.white),
            );
          }
          final resolved = snapshot.data;
          if (resolved == null || resolved.isEmpty) {
            return _fallbackPlaceholder();
          }
          return Image.network(
            resolved,
            fit: BoxFit.contain,
            width: double.infinity,
            height: double.infinity,
            loadingBuilder: (context, child, loadingProgress) {
              if (loadingProgress == null) return child;
              return const Center(
                child: CircularProgressIndicator(color: Colors.white),
              );
            },
            errorBuilder: (_, _, _) => _fallbackPlaceholder(),
          );
        },
      );
    }

    return _fallbackPlaceholder();
  }

  Widget _fallbackPlaceholder() {
    return Container(
      color: const Color(0xFFF1F5F9),
      child: const Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.apartment_rounded,
            size: 44,
            color: AppColors.secondaryText,
          ),
          SizedBox(height: 8),
          Text(
            'Fotoğraf önizlemesi mevcut değil',
            style: TextStyle(
              fontSize: 13,
              color: AppColors.secondaryText,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget imageWidget = _buildImage();
    if (highContrast) {
      imageWidget = ColorFiltered(
        colorFilter: const ColorFilter.matrix(_highContrastMatrix),
        child: imageWidget,
      );
    }

    return Container(
      color: AppColors.primaryText,
      child: Stack(
        fit: StackFit.expand,
        children: [
          imageWidget,
          if (showBoxes && detections.any((d) => d.hasValidBbox))
            CustomPaint(
              painter: BoundingBoxPainter(
                detections: detections,
                imageWidth: imageWidth,
                imageHeight: imageHeight,
              ),
            ),
        ],
      ),
    );
  }
}

/// Normalize edilmiş YOLOv8 [x1, y1, x2, y2] kutularını çizen ressam.
class BoundingBoxPainter extends CustomPainter {
  const BoundingBoxPainter({
    required this.detections,
    required this.imageWidth,
    required this.imageHeight,
  });

  final List<AiDetection> detections;
  final int? imageWidth;
  final int? imageHeight;

  Color _colorForDamage(String damageType) {
    final lower = damageType.toLowerCase();
    if (lower.contains('major') || lower.contains('severe')) {
      return AppColors.criticalRed;
    }
    if (lower.contains('moderate') || lower.contains('crack')) {
      return AppColors.cautionAmber;
    }
    return const Color(0xFF38BDF8);
  }

  Rect _fittedImageRect(Size canvasSize) {
    if (imageWidth == null ||
        imageHeight == null ||
        imageWidth! <= 0 ||
        imageHeight! <= 0) {
      return Offset.zero & canvasSize;
    }

    final fitted = applyBoxFit(
      BoxFit.contain,
      Size(imageWidth!.toDouble(), imageHeight!.toDouble()),
      canvasSize,
    );
    final dest = fitted.destination;
    final dx = (canvasSize.width - dest.width) / 2;
    final dy = (canvasSize.height - dest.height) / 2;
    return Rect.fromLTWH(dx, dy, dest.width, dest.height);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final imageRect = _fittedImageRect(size);

    for (final det in detections) {
      if (!det.hasValidBbox) continue;
      final bbox = det.bbox!;
      final x1 = bbox[0].clamp(0.0, 1.0);
      final y1 = bbox[1].clamp(0.0, 1.0);
      final x2 = bbox[2].clamp(0.0, 1.0);
      final y2 = bbox[3].clamp(0.0, 1.0);

      final rect = Rect.fromLTRB(
        imageRect.left + x1 * imageRect.width,
        imageRect.top + y1 * imageRect.height,
        imageRect.left + x2 * imageRect.width,
        imageRect.top + y2 * imageRect.height,
      );

      final color = _colorForDamage(det.damageType);

      final fillPaint = Paint()
        ..color = color.withValues(alpha: 0.14)
        ..style = PaintingStyle.fill;
      final strokePaint = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4;

      final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(6));
      canvas.drawRRect(rrect, fillPaint);
      canvas.drawRRect(rrect, strokePaint);

      final labelText = '${det.damageType} %${det.confidencePercent}';
      final textPainter = TextPainter(
        text: TextSpan(
          text: labelText,
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout(maxWidth: (size.width - 16).clamp(60.0, size.width));

      final tagWidth = textPainter.width + 12;
      final tagHeight = textPainter.height + 6;
      final tagLeft = rect.left.clamp(
        4.0,
        (size.width - tagWidth - 4).clamp(4.0, size.width),
      );
      final preferredTop = rect.top - tagHeight - 2;
      final tagTop = preferredTop >= 4
          ? preferredTop
          : (rect.top + 4).clamp(4.0, size.height - tagHeight - 4);

      final tagRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(tagLeft, tagTop, tagWidth, tagHeight),
        const Radius.circular(5),
      );
      canvas.drawRRect(
        tagRect,
        Paint()..color = color.withValues(alpha: 0.94),
      );
      textPainter.paint(canvas, Offset(tagLeft + 6, tagTop + 3));
    }
  }

  @override
  bool shouldRepaint(covariant BoundingBoxPainter oldDelegate) {
    return oldDelegate.detections != detections ||
        oldDelegate.imageWidth != imageWidth ||
        oldDelegate.imageHeight != imageHeight;
  }
}

/// Yakınlaştırma (Büyüt), kontrast ve kutu gizleme destekli tam ekran fotoğraf inceleme.
class FullscreenAnnotatedPhotoScreen extends StatefulWidget {
  const FullscreenAnnotatedPhotoScreen({
    super.key,
    this.localPath,
    this.networkUrl,
    required this.detections,
    this.imageWidth,
    this.imageHeight,
    this.initialShowBoxes = true,
    this.title = 'Fotoğraf İnceleme',
  });

  final String? localPath;
  final String? networkUrl;
  final List<AiDetection> detections;
  final int? imageWidth;
  final int? imageHeight;
  final bool initialShowBoxes;
  final String title;

  @override
  State<FullscreenAnnotatedPhotoScreen> createState() =>
      _FullscreenAnnotatedPhotoScreenState();
}

class _FullscreenAnnotatedPhotoScreenState
    extends State<FullscreenAnnotatedPhotoScreen> {
  late bool _showBoxes = widget.initialShowBoxes;
  bool _highContrast = false;

  @override
  Widget build(BuildContext context) {
    final hasBboxes = widget.detections.any((d) => d.hasValidBbox);

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(widget.title),
        actions: [
          TextButton.icon(
            onPressed: () {
              setState(() {
                _highContrast = !_highContrast;
              });
            },
            style: TextButton.styleFrom(
              foregroundColor:
                  _highContrast ? const Color(0xFFFDE047) : Colors.white,
            ),
            icon: const Icon(Icons.contrast_rounded, size: 18),
            label: const Text('Kontrast'),
          ),
          if (hasBboxes)
            TextButton.icon(
              onPressed: () {
                setState(() {
                  _showBoxes = !_showBoxes;
                });
              },
              style: TextButton.styleFrom(foregroundColor: Colors.white),
              icon: Icon(
                _showBoxes
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                size: 18,
              ),
              label: Text(_showBoxes ? 'Gizle' : 'Göster'),
            ),
        ],
      ),
      body: InteractiveViewer(
        minScale: 1.0,
        maxScale: 4.5,
        child: Center(
          child: AnnotatedPhotoCanvas(
            localPath: widget.localPath,
            networkUrl: widget.networkUrl,
            detections: widget.detections,
            imageWidth: widget.imageWidth,
            imageHeight: widget.imageHeight,
            showBoxes: _showBoxes && hasBboxes,
            highContrast: _highContrast,
          ),
        ),
      ),
    );
  }
}
