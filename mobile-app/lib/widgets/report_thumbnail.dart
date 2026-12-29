import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../models/triage_result.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';

/// Rapor kartlarında yerel veya bulut (URL) küçük önizleme görselini gösterir.
class ReportThumbnail extends StatelessWidget {
  const ReportThumbnail({
    super.key,
    required this.report,
    this.size = 60,
    this.radius = 12,
    this.fallbackIcon = Icons.apartment_rounded,
  });

  final TriageResult report;
  final double size;
  final double radius;
  final IconData fallbackIcon;

  @override
  Widget build(BuildContext context) {
    final localPath = _resolveLocalPath(report);
    final remoteUrl = _resolveRemoteUrl(report);

    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(
        width: size,
        height: size,
        child: _buildContent(localPath, remoteUrl),
      ),
    );
  }

  String? _resolveLocalPath(TriageResult item) {
    final mainPath = item.imagePath;
    if (mainPath != null &&
        mainPath.isNotEmpty &&
        File(mainPath).existsSync()) {
      return mainPath;
    }
    for (final p in item.photos) {
      if (p.localPath != null &&
          p.localPath!.isNotEmpty &&
          File(p.localPath!).existsSync()) {
        return p.localPath;
      }
    }
    return null;
  }

  String? _resolveRemoteUrl(TriageResult item) {
    for (final p in item.photos) {
      final url = p.photoUrl?.trim();
      if (url != null && url.isNotEmpty) {
        return url;
      }
    }
    return null;
  }

  Widget _buildContent(String? localPath, String? remoteUrl) {
    if (localPath != null) {
      return Image.file(
        File(localPath),
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _placeholder(),
      );
    }

    if (remoteUrl != null) {
      return FutureBuilder<String?>(
        future: ApiService().resolvePhotoUrl(remoteUrl),
        builder: (context, snapshot) {
          final resolved = snapshot.data;
          if (snapshot.connectionState == ConnectionState.waiting) {
            return Container(
              color: const Color(0xFFF1F5F9),
              child: const Center(
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.primarySlate,
                  ),
                ),
              ),
            );
          }
          if (resolved == null || resolved.isEmpty) {
            return _placeholder();
          }
          return Image.network(
            resolved,
            fit: BoxFit.cover,
            loadingBuilder: (_, child, progress) {
              if (progress == null) return child;
              return Container(
                color: const Color(0xFFF1F5F9),
                child: const Center(
                  child: SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppColors.primarySlate,
                    ),
                  ),
                ),
              );
            },
            errorBuilder: (_, _, _) => _placeholder(),
          );
        },
      );
    }

    return _placeholder();
  }

  Widget _placeholder() {
    return Container(
      color: const Color(0xFFF1F5F9),
      child: Center(
        child: Icon(
          fallbackIcon,
          size: size * 0.44,
          color: AppColors.secondaryText,
        ),
      ),
    );
  }
}
