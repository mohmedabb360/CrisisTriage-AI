import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/triage_result.dart';
import '../services/local_storage_service.dart';
import '../theme/app_theme.dart';

/// CrisisTriage-AI analiz sonucu ekranı (5._analiz_sonucu.html tasarımına uyumlu).
class ResultScreen extends StatefulWidget {
  const ResultScreen({
    super.key,
    required this.result,
    this.isAlreadySaved = false,
    this.onReportSaved,
  });

  final TriageResult result;
  final bool isAlreadySaved;
  final VoidCallback? onReportSaved;

  @override
  State<ResultScreen> createState() => _ResultScreenState();
}

class _ResultScreenState extends State<ResultScreen> {
  static const List<String> _turkishMonths = [
    'Oca',
    'Şub',
    'Mar',
    'Nis',
    'May',
    'Haz',
    'Tem',
    'Ağu',
    'Eyl',
    'Eki',
    'Kas',
    'Ara',
  ];

  final _storageService = LocalStorageService();

  late bool _isSaved = widget.isAlreadySaved;
  bool _isSaving = false;

  String _formatTurkishDate(DateTime date) {
    final month = _turkishMonths[date.month - 1];
    final hour = date.hour.toString().padLeft(2, '0');
    final minute = date.minute.toString().padLeft(2, '0');
    return '${date.day} $month ${date.year}, $hour:$minute';
  }

  String _shortReportId(String rawId) {
    final digits = rawId.replaceAll(RegExp(r'\D'), '');
    if (digits.length >= 4) {
      return digits.substring(digits.length - 4);
    }
    if (rawId.length >= 4) {
      return rawId.substring(rawId.length - 4).toUpperCase();
    }
    return rawId.padLeft(4, '0').toUpperCase();
  }

  Future<void> _saveReport() async {
    if (_isSaved || _isSaving) return;

    setState(() {
      _isSaving = true;
    });

    await _storageService.saveInspectionResult(widget.result);

    if (!mounted) return;

    setState(() {
      _isSaving = false;
      _isSaved = true;
    });

    widget.onReportSaved?.call();

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Rapor yerel geçmişe kaydedildi.'),
      ),
    );
  }

  Future<void> _shareReport() async {
    final result = widget.result;
    final visuals = _TriageVisuals.fromCode(result.triageCode);
    final label = (result.buildingLabel != null &&
            result.buildingLabel!.trim().isNotEmpty)
        ? result.buildingLabel!.trim()
        : 'Belirtilmedi';

    final detectionsText = result.aiDetections.isEmpty
        ? 'Belirgin yapısal çatlak tespit edilmedi.'
        : result.aiDetections
            .map((d) => '- ${d.damageType} (%${d.confidencePercent})')
            .join('\n');

    final survey = result.surveySummary;
    final surveyItems = <String>[
      if (survey.doorJammed) 'Kapı/pencere sıkışması',
      if (survey.rebarVisible) 'Demir donatı görünürlüğü',
      if (survey.xCracks) 'Çapraz (X) çatlak',
      if (survey.buildingTilted) 'Binada eğilme',
    ];
    final surveyText =
        surveyItems.isEmpty ? 'Kritik belirti işaretlenmedi' : surveyItems.join(', ');

    final reportSummary = '''
CrisisTriage-AI — Yapısal Hasar Raporu
Rapor No: #TRJ-${_shortReportId(result.id)}
Tarih: ${_formatTurkishDate(result.createdAt)}
Bina / Konum: $label
Durum: ${visuals.bannerTitle} (${visuals.bannerSubtitle})

Yapay Zekâ (YOLOv8) Tespitleri:
$detectionsText

Saha Anketi Bulguları: $surveyText

Tavsiye: ${result.recommendation}
'''
        .trim();

    await Clipboard.setData(ClipboardData(text: reportSummary));

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Rapor özeti panoya kopyalandı. AFAD veya yetkili ekiplerle paylaşabilirsiniz.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final result = widget.result;
    final visuals = _TriageVisuals.fromCode(result.triageCode);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            _buildTopHeader(context),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 480),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildStatusBanner(visuals),
                        const SizedBox(height: 16),
                        _buildPhotoCard(result),
                        const SizedBox(height: 16),
                        _buildFindingsCard(result),
                        const SizedBox(height: 16),
                        _buildAdviceCard(result, visuals),
                        const SizedBox(height: 8),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            _buildBottomActions(),
          ],
        ),
      ),
    );
  }

  Widget _buildTopHeader(BuildContext context) {
    final result = widget.result;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: const BoxDecoration(
        color: AppColors.background,
        border: Border(
          bottom: BorderSide(color: Color(0xFFCBD5E1)),
        ),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Row(
            children: [
              Material(
                color: AppColors.surface,
                shape: const CircleBorder(
                  side: BorderSide(color: Color(0xFFCBD5E1)),
                ),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => Navigator.of(context).pop(),
                  child: const SizedBox(
                    width: 44,
                    height: 44,
                    child: Icon(
                      Icons.arrow_back,
                      size: 20,
                      color: AppColors.primaryText,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Analiz Sonucu',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primaryText,
                      ),
                    ),
                    Text(
                      '#TRJ-${_shortReportId(result.id)} • ${_formatTurkishDate(result.createdAt)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: Color(0xFF283044),
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatusBanner(_TriageVisuals visuals) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: visuals.bannerColor,
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        boxShadow: [
          BoxShadow(
            color: visuals.bannerColor.withValues(alpha: 0.28),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              visuals.icon,
              size: 28,
              color: Colors.white,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  visuals.bannerTitle,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  visuals.bannerSubtitle,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: Colors.white,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPhotoCard(TriageResult result) {
    final filePath = result.imagePath;
    final hasFile = filePath != null &&
        filePath.isNotEmpty &&
        File(filePath).existsSync();
    final hasLabel = result.buildingLabel != null &&
        result.buildingLabel!.trim().isNotEmpty;

    final maxConfidence = result.aiDetections.isEmpty
        ? null
        : result.aiDetections
            .map((d) => d.confidencePercent)
            .reduce((a, b) => a > b ? a : b);

    return Container(
      decoration: _cardDecoration(),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 240,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (hasFile)
                    Image.file(
                      File(filePath),
                      fit: BoxFit.cover,
                    )
                  else
                    Container(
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
                    ),
                  if (hasLabel)
                    Positioned(
                      top: 12,
                      left: 12,
                      right: 12,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primaryText.withValues(alpha: 0.78),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.location_on_outlined,
                                size: 14,
                                color: Colors.white,
                              ),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  result.buildingLabel!.trim(),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  if (result.aiDetections.isNotEmpty)
                    Positioned(
                      left: 12,
                      right: 12,
                      bottom: 12,
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: result.aiDetections.take(3).map((det) {
                          final severity = _severityColors(det.damageType);
                          return Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: severity.chipBg,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: severity.border),
                            ),
                            child: Text(
                              '${det.damageType} %${det.confidencePercent}',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: severity.chipFg,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: const BoxDecoration(
                color: AppColors.surface,
                border: Border(
                  top: BorderSide(color: Color(0xFFCBD5E1)),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Model: YOLOv8',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: Color(0xFF283044),
                    ),
                  ),
                  Text(
                    maxConfidence != null
                        ? 'Güven: %$maxConfidence'
                        : 'Tespit: 0',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.primaryText,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFindingsCard(TriageResult result) {
    final survey = result.surveySummary;
    final hasAnySurveyFlag = survey.doorJammed ||
        survey.rebarVisible ||
        survey.xCracks ||
        survey.buildingTilted;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              Icon(
                Icons.fact_check_outlined,
                size: 22,
                color: AppColors.emergencyRed,
              ),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Yapay Zekâ ve Anket Bulguları',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primaryText,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (result.aiDetections.isEmpty)
            const _FindingTile(
              icon: Icons.verified_outlined,
              iconColor: Color(0xFF003914),
              backgroundColor: Color(0xFFC5FFC8),
              textColor: Color(0xFF003914),
              title: 'Belirgin Yapısal Çatlak Tespit Edilmedi',
              subtitle:
                  'Fotoğrafta YOLOv8 tarafından yüksek riskli çatlak görülmedi.',
            )
          else
            ...result.aiDetections.map((det) {
              final severity = _severityColors(det.damageType);
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _FindingTile(
                  icon: severity.icon,
                  iconColor: severity.iconColor,
                  backgroundColor: severity.tileBg,
                  textColor: severity.tileText,
                  title: det.damageType,
                  subtitle:
                      'YOLOv8 yapay zekâ tespiti (%${det.confidencePercent} güven)',
                ),
              );
            }),
          if (survey.rebarVisible) ...[
            const SizedBox(height: 8),
            _FindingTile(
              icon: Icons.grid_on_outlined,
              iconColor: AppColors.criticalRed,
              backgroundColor: const Color(0xFFFFEDEA).withValues(alpha: 0.7),
              textColor: const Color(0xFF690005),
              title: 'Demir Donatı Açığa Çıkmış',
              subtitle: 'Saha anketi: beton kabuk dökülmesi veya donatı görünür',
            ),
          ],
          if (survey.buildingTilted) ...[
            const SizedBox(height: 8),
            _FindingTile(
              icon: Icons.domain_disabled_outlined,
              iconColor: AppColors.criticalRed,
              backgroundColor: const Color(0xFFFFEDEA).withValues(alpha: 0.7),
              textColor: const Color(0xFF690005),
              title: 'Binada Gözle Görülür Eğilme',
              subtitle: 'Saha anketi: yapısal eğilme belirtisi bildirildi',
            ),
          ],
          if (survey.xCracks) ...[
            const SizedBox(height: 8),
            _FindingTile(
              icon: Icons.crisis_alert_outlined,
              iconColor: const Color(0xFF6E3900),
              backgroundColor: const Color(0xFFFFEDE3).withValues(alpha: 0.8),
              textColor: const Color(0xFF6E3900),
              title: 'Duvarda Çapraz (X) Çatlak',
              subtitle: 'Saha anketi: kesme çatlağı gözlemlendi',
            ),
          ],
          if (survey.doorJammed) ...[
            const SizedBox(height: 8),
            const _FindingTile(
              icon: Icons.door_front_door_outlined,
              iconColor: Color(0xFF283044),
              backgroundColor: Color(0xFFF1F5F9),
              textColor: AppColors.primaryText,
              title: 'Kapı ve Pencerelerde Sıkışma',
              subtitle: 'Saha anketi: kat düzleminde deformasyon göstergesi',
            ),
          ],
          if (!hasAnySurveyFlag) ...[
            const SizedBox(height: 8),
            const _FindingTile(
              icon: Icons.checklist_rtl_outlined,
              iconColor: Color(0xFF283044),
              backgroundColor: Color(0xFFF1F5F9),
              textColor: AppColors.primaryText,
              title: 'Ankette Kritik Belirti İşaretlenmedi',
              subtitle:
                  'Kullanıcı tarafından ek yapısal deformasyon belirtisi bildirilmedi.',
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildAdviceCard(TriageResult result, _TriageVisuals visuals) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: visuals.containerColor,
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        border: Border.all(
          color: visuals.bannerColor.withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.health_and_safety_outlined,
                size: 20,
                color: visuals.onContainerColor,
              ),
              const SizedBox(width: 8),
              Text(
                'Güvenlik Tavsiyesi',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: visuals.onContainerColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            result.recommendation,
            style: TextStyle(
              fontSize: 14,
              color: visuals.onContainerColor,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomActions() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(
          top: BorderSide(color: Color(0xFFCBD5E1)),
        ),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: OutlinedButton.icon(
                    onPressed: (_isSaved || _isSaving) ? null : _saveReport,
                    style: OutlinedButton.styleFrom(
                      backgroundColor: _isSaved
                          ? const Color(0xFFC5FFC8)
                          : AppColors.surface,
                      foregroundColor: _isSaved
                          ? const Color(0xFF003914)
                          : AppColors.primaryText,
                      side: BorderSide(
                        color: _isSaved
                            ? AppColors.safeGreen
                            : const Color(0xFFCBD5E1),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: _isSaving
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Icon(
                            _isSaved
                                ? Icons.bookmark_added
                                : Icons.bookmark_add_outlined,
                            size: 20,
                          ),
                    label: Text(
                      _isSaved ? 'Kaydedildi' : 'Raporu Kaydet',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: ElevatedButton.icon(
                    onPressed: _shareReport,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.emergencyRed,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: const Icon(Icons.share_location, size: 20),
                    label: const Text(
                      'Konum ile Paylaş',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  _SeverityPalette _severityColors(String damageType) {
    final lower = damageType.toLowerCase();
    if (lower.contains('major') || lower.contains('severe')) {
      return _SeverityPalette(
        chipBg: AppColors.criticalRed,
        chipFg: Colors.white,
        border: Colors.white.withValues(alpha: 0.4),
        tileBg: const Color(0xFFFFEDEA).withValues(alpha: 0.7),
        tileText: const Color(0xFF690005),
        iconColor: AppColors.criticalRed,
        icon: Icons.dangerous,
      );
    }
    if (lower.contains('moderate') || lower.contains('crack')) {
      return _SeverityPalette(
        chipBg: const Color(0xFFFFEDE3),
        chipFg: const Color(0xFF6E3900),
        border: AppColors.cautionAmber,
        tileBg: const Color(0xFFFFEDE3).withValues(alpha: 0.8),
        tileText: const Color(0xFF6E3900),
        iconColor: AppColors.cautionAmber,
        icon: Icons.warning_amber_rounded,
      );
    }
    return _SeverityPalette(
      chipBg: AppColors.primaryText.withValues(alpha: 0.85),
      chipFg: Colors.white,
      border: Colors.white.withValues(alpha: 0.35),
      tileBg: const Color(0xFFF1F5F9),
      tileText: AppColors.primaryText,
      iconColor: const Color(0xFF283044),
      icon: Icons.analytics_outlined,
    );
  }

  BoxDecoration _cardDecoration() {
    return BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppTheme.cardRadius),
      border: Border.all(color: const Color(0xFFCBD5E1)),
      boxShadow: [
        BoxShadow(
          color: AppColors.primaryText.withValues(alpha: 0.06),
          blurRadius: 8,
          offset: const Offset(0, 2),
        ),
      ],
    );
  }
}

class _TriageVisuals {
  const _TriageVisuals({
    required this.bannerColor,
    required this.containerColor,
    required this.onContainerColor,
    required this.bannerTitle,
    required this.bannerSubtitle,
    required this.icon,
  });

  final Color bannerColor;
  final Color containerColor;
  final Color onContainerColor;
  final String bannerTitle;
  final String bannerSubtitle;
  final IconData icon;

  factory _TriageVisuals.fromCode(String code) {
    switch (code.trim().toUpperCase()) {
      case 'RED':
        return const _TriageVisuals(
          bannerColor: AppColors.criticalRed,
          containerColor: Color(0xFFFFEDEA),
          onContainerColor: Color(0xFF690005),
          bannerTitle: 'TRİYAJ KODU: KIRMIZI',
          bannerSubtitle: 'Yüksek Risk — Binayı Derhal Tahliye Edin',
          icon: Icons.report_outlined,
        );
      case 'YELLOW':
        return const _TriageVisuals(
          bannerColor: AppColors.cautionAmber,
          containerColor: Color(0xFFFFEDE3),
          onContainerColor: Color(0xFF6E3900),
          bannerTitle: 'TRİYAJ KODU: SARI',
          bannerSubtitle: 'Orta Risk — Yetkili Mühendis Onayı Beklenmeli',
          icon: Icons.warning_amber_rounded,
        );
      case 'GREEN':
      default:
        return const _TriageVisuals(
          bannerColor: AppColors.safeGreen,
          containerColor: Color(0xFFC5FFC8),
          onContainerColor: Color(0xFF003914),
          bannerTitle: 'TRİYAJ KODU: YEŞİL',
          bannerSubtitle: 'Düşük Risk — Ön Değerlendirme Güvenli',
          icon: Icons.verified_user_outlined,
        );
    }
  }
}

class _SeverityPalette {
  const _SeverityPalette({
    required this.chipBg,
    required this.chipFg,
    required this.border,
    required this.tileBg,
    required this.tileText,
    required this.iconColor,
    required this.icon,
  });

  final Color chipBg;
  final Color chipFg;
  final Color border;
  final Color tileBg;
  final Color tileText;
  final Color iconColor;
  final IconData icon;
}

class _FindingTile extends StatelessWidget {
  const _FindingTile({
    required this.icon,
    required this.iconColor,
    required this.backgroundColor,
    required this.textColor,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final Color iconColor;
  final Color backgroundColor;
  final Color textColor;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(icon, size: 18, color: iconColor),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: textColor,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 12,
                    color: textColor,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
