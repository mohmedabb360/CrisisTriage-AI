import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/triage_result.dart';
import '../services/api_service.dart';
import '../services/local_storage_service.dart';
import '../services/offline_queue_service.dart';
import '../services/pdf_report_service.dart';
import '../theme/app_theme.dart';
import '../widgets/annotated_photo_viewer.dart';
import '../widgets/report_badges.dart';

/// CrisisTriage-AI analiz sonucu ekranı (v3.0 — çoklu fotoğraf, yasal uyarı, mühendise gönderim).
class ResultScreen extends StatefulWidget {
  const ResultScreen({
    super.key,
    required this.result,
    this.isAlreadySaved = false,
    this.accessToken,
    this.onReportSaved,
    this.onReturnToHome,
  });

  final TriageResult result;
  final bool isAlreadySaved;
  final String? accessToken;
  final VoidCallback? onReportSaved;
  final VoidCallback? onReturnToHome;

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
  final _apiService = ApiService();
  final _pdfService = PdfReportService();
  final _offlineQueue = OfflineQueueService();

  late bool _isSaved = widget.isAlreadySaved;
  bool _isSaving = false;
  bool _isExportingPdf = false;
  bool _showBoxes = true;
  int _selectedPhotoIndex = 0;

  List<ReportPhoto> _buildDisplayPhotos(TriageResult result) {
    if (result.photos.isNotEmpty) {
      return result.photos;
    }
    if (result.imagePath != null && result.imagePath!.isNotEmpty) {
      return [
        ReportPhoto(
          id: '${result.id}-legacy',
          localPath: result.imagePath,
          photoType: 'Bina Fotoğrafı',
          width: result.imageWidth,
          height: result.imageHeight,
          worstSeverity: result.effectiveTriageCode,
          detections: result.aiDetections,
        ),
      ];
    }
    return const [];
  }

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

    var syncedRemote = false;
    final token = widget.accessToken;
    if (token != null && token.isNotEmpty) {
      try {
        await _apiService.saveReport(widget.result, token);
        await _offlineQueue.removeFromQueue(widget.result.id);
        syncedRemote = true;
      } catch (_) {
        await _offlineQueue.enqueueReport(widget.result);
      }
    } else {
      await _offlineQueue.enqueueReport(widget.result);
    }

    if (!mounted) return;

    setState(() {
      _isSaving = false;
      _isSaved = true;
    });

    widget.onReportSaved?.call();

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          syncedRemote
              ? 'Rapor kaydedildi ve mühendis onay sırasına (PENDING_REVIEW) gönderildi.'
              : 'Çevrimdışı mod: Rapor kuyruğa alındı, internet gelince otomatik gönderilecek.',
        ),
      ),
    );
  }

  void _showQrDialog() {
    final qrData = _pdfService.buildQrPayload(widget.result);
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        ),
        title: Text(
          'Rapor QR Kodu (#TRJ-${_shortReportId(widget.result.id)})',
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFCBD5E1)),
              ),
              child: QrImageView(
                data: qrData,
                version: QrVersions.auto,
                size: 196,
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'Bu kodu tarayarak bina triyaj özetine ve konum bağlantısına hızlıca ulaşabilirsiniz.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: AppColors.secondaryText),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Kapat'),
          ),
        ],
      ),
    );
  }

  Future<void> _shareReport() async {
    final result = widget.result;
    final visuals = _TriageVisuals.fromCode(result.effectiveTriageCode);

    final detectionsText = result.aiDetections.isEmpty
        ? 'Belirgin yapısal çatlak tespit edilmedi.'
        : result.aiDetections
            .map((d) => '- ${d.damageType} (%${d.confidencePercent})')
            .join('\n');

    final survey = result.surveySummary;
    final surveyLines = [
      '- Kapı/pencere sıkışması: ${survey.resolvedDoorJammed.labelTr}',
      '- Demir donatı görünürlüğü: ${survey.resolvedRebarVisible.labelTr}',
      '- Çapraz (X) çatlak: ${survey.resolvedXCracks.labelTr}',
      '- Binada eğilme: ${survey.resolvedBuildingTilted.labelTr}',
    ].join('\n');

    final gpsLine = result.hasLocation
        ? '\nGPS: ${result.latitude!.toStringAsFixed(6)}, ${result.longitude!.toStringAsFixed(6)}\nHarita: ${result.googleMapsUrl}'
        : '';

    final floorLine =
        result.floorCount != null ? '\nKat Sayısı: ${result.floorCount}' : '';
    final uavtLine = (result.uavtCode != null && result.uavtCode!.trim().isNotEmpty)
        ? '\nUAVT Kodu (Manuel): ${result.uavtCode}'
        : '';

    final reportSummary = '''
CrisisTriage-AI — Yapısal Hasar Ön Değerlendirme Raporu
Rapor No: #TRJ-${_shortReportId(result.id)}
Tarih: ${_formatTurkishDate(result.createdAt)}
Bina / Konum: ${result.displayTitle}$floorLine$uavtLine$gpsLine
İş Akışı Durumu: ${result.workflowLabelTr}
Durum: ${visuals.bannerTitle} (${visuals.bannerSubtitle})

Yapay Zekâ (YOLOv8) Tespitleri:
$detectionsText

Akıllı Saha Anketi:
$surveyLines

Tavsiye: ${result.recommendation}
'''
        .trim();

    try {
      await SharePlus.instance.share(
        ShareParams(
          text: reportSummary,
          subject: 'CrisisTriage-AI — #TRJ-${_shortReportId(result.id)}',
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Paylaşım penceresi açılamadı.'),
        ),
      );
    }
  }

  Future<void> _sendEmergencySms() async {
    final result = widget.result;
    final gps = result.hasLocation
        ? '${result.latitude!.toStringAsFixed(5)},${result.longitude!.toStringAsFixed(5)}'
        : 'GPS_YOK';
    final flags = <String>[
      if (result.surveySummary.resolvedRebarVisible == SurveyAnswer.yes)
        'DEMIR',
      if (result.surveySummary.resolvedBuildingTilted == SurveyAnswer.yes)
        'EGILME',
      if (result.surveySummary.resolvedXCracks == SurveyAnswer.yes) 'X_CATLAK',
      if (result.surveySummary.resolvedDoorJammed == SurveyAnswer.yes)
        'KAPI_SIKISMA',
    ];
    final damageSummary = flags.isEmpty ? 'ON_BILDIRIM' : flags.join(',');
    final smsBody =
        'CRISIS-AI|${result.effectiveTriageCode}|${result.displayTitle}|$gps|$damageSummary';
    final uri = Uri(
      scheme: 'sms',
      queryParameters: {'body': smsBody},
    );
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('SMS uygulaması açılamadı.')),
        );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('SMS uygulaması açılamadı.')),
      );
    }
  }

  Future<void> _exportAndSharePdf() async {
    if (_isExportingPdf) return;

    setState(() {
      _isExportingPdf = true;
    });

    try {
      final pdfFile = await _pdfService.generateReportPdf(widget.result);
      if (!mounted) return;
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(pdfFile.path)],
          text:
              'CrisisTriage-AI Yapısal Hasar Raporu (#TRJ-${_shortReportId(widget.result.id)})',
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('PDF raporu oluşturulurken bir hata oluştu.'),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isExportingPdf = false;
        });
      }
    }
  }

  void _handleBack() {
    Navigator.of(context).pop();
    widget.onReturnToHome?.call();
  }

  @override
  Widget build(BuildContext context) {
    final result = widget.result;
    final visuals = _TriageVisuals.fromCode(result.effectiveTriageCode);
    final displayPhotos = _buildDisplayPhotos(result);

    return PopScope(
      canPop: widget.onReturnToHome == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _handleBack();
        }
      },
      child: Scaffold(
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
                          const SizedBox(height: 10),
                          _buildWorkflowComparisonCard(result),
                          if (result.isRed) ...[
                            const SizedBox(height: 10),
                            _buildRedEmergencyWarning(),
                          ],
                          if (result.hasLocation) ...[
                            const SizedBox(height: 12),
                            _buildLocationChip(result),
                          ],
                          const SizedBox(height: 14),
                          _buildPhotoGalleryCard(result, displayPhotos),
                          const SizedBox(height: 14),
                          _buildFindingsCard(result),
                          if (result.engineerNote != null &&
                              result.engineerNote!.trim().isNotEmpty) ...[
                            const SizedBox(height: 14),
                            _buildEngineerNoteCard(result),
                          ],
                          if (result.fieldNote != null &&
                              result.fieldNote!.trim().isNotEmpty) ...[
                            const SizedBox(height: 14),
                            _buildFieldNoteCard(result),
                          ],
                          const SizedBox(height: 14),
                          _buildAdviceCard(result, visuals),
                          const SizedBox(height: 14),
                          _buildLegalDisclaimerCard(),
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
                  onTap: _handleBack,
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
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: Color(0xFF283044),
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Material(
                color: AppColors.surface,
                shape: const CircleBorder(
                  side: BorderSide(color: Color(0xFFCBD5E1)),
                ),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: _sendEmergencySms,
                  child: const Tooltip(
                    message: 'Acil SMS Gönder (2G)',
                    child: SizedBox(
                      width: 40,
                      height: 40,
                      child: Icon(
                        Icons.sms_outlined,
                        size: 19,
                        color: AppColors.primarySlate,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Material(
                color: AppColors.surface,
                shape: const CircleBorder(
                  side: BorderSide(color: Color(0xFFCBD5E1)),
                ),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: _showQrDialog,
                  child: const Tooltip(
                    message: 'QR Kodu Göster',
                    child: SizedBox(
                      width: 44,
                      height: 44,
                      child: Icon(
                        Icons.qr_code_2_rounded,
                        size: 20,
                        color: AppColors.primaryText,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Material(
                color: AppColors.surface,
                shape: const CircleBorder(
                  side: BorderSide(color: Color(0xFFCBD5E1)),
                ),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: _isExportingPdf ? null : _exportAndSharePdf,
                  child: Tooltip(
                    message: 'PDF Raporu Paylaş',
                    child: SizedBox(
                      width: 44,
                      height: 44,
                      child: _isExportingPdf
                          ? const Padding(
                              padding: EdgeInsets.all(12),
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppColors.emergencyRed,
                              ),
                            )
                          : const Icon(
                              Icons.picture_as_pdf_outlined,
                              size: 20,
                              color: AppColors.emergencyRed,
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
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  visuals.bannerSubtitle,
                  style: const TextStyle(
                    fontSize: 13.5,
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

  Widget _buildWorkflowComparisonCard(TriageResult result) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: _cardDecoration(),
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          WorkflowStatusPill(status: result.workflowStatus),
          if (result.finalTriageCode != null) ...[
            _MiniLabelPill(
              label: 'Yapay Zekâ: ${AppTheme.triageLabelTr(result.resolvedAiTriageCode)}',
              bgColor: const Color(0xFFF1F5F9),
              textColor: AppColors.primaryText,
            ),
            _MiniLabelPill(
              label: 'Mühendis: ${AppTheme.triageLabelTr(result.finalTriageCode!)}',
              bgColor: const Color(0xFFEFF6FF),
              textColor: const Color(0xFF1E40AF),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildRedEmergencyWarning() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.criticalRedBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppColors.criticalRed,
          width: 1.4,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              Icon(
                Icons.emergency_rounded,
                color: AppColors.criticalRed,
                size: 22,
              ),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'ACİL GÜVENLİK UYARISI',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppColors.criticalRed,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Kritik hasar göstergeleri tespit edildi. Can güvenliğiniz için binayı derhal terk edin, içeri girmeyin ve acil durumda 112\'yi arayın.',
            style: TextStyle(
              fontSize: 12.5,
              color: Color(0xFF450A0A),
              height: 1.4,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 42,
                  child: ElevatedButton.icon(
                    onPressed: () => showEmergencyDialog(context),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.criticalRed,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    icon: const Icon(Icons.phone_in_talk_rounded, size: 17),
                    label: const Text(
                      '112 Acil Ara',
                      style:
                          TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SizedBox(
                  height: 42,
                  child: OutlinedButton.icon(
                    onPressed: _sendEmergencySms,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.criticalRed,
                      side: const BorderSide(color: AppColors.criticalRed),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    icon: const Icon(Icons.sms_outlined, size: 17),
                    label: const Text(
                      'Acil SMS',
                      style:
                          TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLocationChip(TriageResult result) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFCBD5E1)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.my_location,
            size: 18,
            color: AppColors.emergencyRed,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'GPS: ${result.latitude!.toStringAsFixed(5)}, ${result.longitude!.toStringAsFixed(5)}',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.primaryText,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const Text(
            'Harita linki eklenir',
            style: TextStyle(
              fontSize: 11,
              color: AppColors.secondaryText,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPhotoGalleryCard(
    TriageResult result,
    List<ReportPhoto> displayPhotos,
  ) {
    if (displayPhotos.isEmpty) {
      return Container(
        height: 180,
        decoration: _cardDecoration(),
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

    final safeIndex = _selectedPhotoIndex.clamp(0, displayPhotos.length - 1);
    final activePhoto = displayPhotos[safeIndex];
    final activeDetections = activePhoto.detections.isNotEmpty
        ? activePhoto.detections
        : (displayPhotos.length == 1 ? result.aiDetections : <AiDetection>[]);
    final hasBboxes = activeDetections.any((d) => d.hasValidBbox);

    return Container(
      decoration: _cardDecoration(),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            GestureDetector(
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => FullscreenAnnotatedPhotoScreen(
                      localPath: activePhoto.localPath,
                      networkUrl: activePhoto.photoUrl,
                      detections: activeDetections,
                      imageWidth: activePhoto.width ?? result.imageWidth,
                      imageHeight: activePhoto.height ?? result.imageHeight,
                      initialShowBoxes: _showBoxes,
                      title: 'Fotoğraf ${safeIndex + 1}/${displayPhotos.length}',
                    ),
                  ),
                );
              },
              child: SizedBox(
                height: 250,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    AnnotatedPhotoCanvas(
                      localPath: activePhoto.localPath,
                      networkUrl: activePhoto.photoUrl,
                      detections: activeDetections,
                      imageWidth: activePhoto.width ?? result.imageWidth,
                      imageHeight: activePhoto.height ?? result.imageHeight,
                      showBoxes: _showBoxes && hasBboxes,
                    ),
                    Positioned(
                      top: 10,
                      left: 10,
                      right: 10,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Flexible(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.primaryText
                                    .withValues(alpha: 0.8),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                '${safeIndex + 1}/${displayPhotos.length} • ${activePhoto.photoType}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color:
                                  AppColors.primaryText.withValues(alpha: 0.8),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.fullscreen,
                                  size: 15,
                                  color: Colors.white,
                                ),
                                SizedBox(width: 3),
                                Text(
                                  'Büyüt',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (activePhoto.caption != null &&
                activePhoto.caption!.trim().isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                child: Text(
                  activePhoto.caption!.trim(),
                  style: const TextStyle(
                    fontSize: 12,
                    fontStyle: FontStyle.italic,
                    color: AppColors.secondaryText,
                  ),
                ),
              ),
            if (displayPhotos.length > 1)
              SizedBox(
                height: 70,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                  itemCount: displayPhotos.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    final item = displayPhotos[index];
                    final selected = index == safeIndex;
                    final hasLocal = item.localPath != null &&
                        item.localPath!.isNotEmpty &&
                        File(item.localPath!).existsSync();

                    return GestureDetector(
                      onTap: () {
                        setState(() {
                          _selectedPhotoIndex = index;
                        });
                      },
                      child: Container(
                        width: 54,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: selected
                                ? AppColors.emergencyRed
                                : const Color(0xFFCBD5E1),
                            width: selected ? 2.2 : 1.0,
                          ),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: hasLocal
                              ? Image.file(
                                  File(item.localPath!),
                                  fit: BoxFit.cover,
                                )
                              : Container(
                                  color: const Color(0xFFF1F5F9),
                                  child: Center(
                                    child: Text(
                                      '#${index + 1}',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.primaryText,
                                      ),
                                    ),
                                  ),
                                ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: const BoxDecoration(
                color: AppColors.surface,
                border: Border(
                  top: BorderSide(color: Color(0xFFCBD5E1)),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'YOLOv8 • ${activeDetections.length} tespit (Toplam: ${result.aiDetections.length})',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF283044),
                      ),
                    ),
                  ),
                  if (hasBboxes)
                    TextButton.icon(
                      onPressed: () {
                        setState(() {
                          _showBoxes = !_showBoxes;
                        });
                      },
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.emergencyRed,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        minimumSize: const Size(0, 34),
                      ),
                      icon: Icon(
                        _showBoxes
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        size: 16,
                      ),
                      label: Text(
                        _showBoxes ? 'Kutuları Gizle' : 'Kutuları Göster',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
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
    final hasMetadata = result.floorCount != null ||
        (result.uavtCode != null && result.uavtCode!.trim().isNotEmpty);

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
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primaryText,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _MiniLabelPill(
                label: 'Bina: ${result.displayTitle}',
                bgColor: const Color(0xFFF1F5F9),
                textColor: AppColors.primaryText,
              ),
              if (result.floorCount != null)
                _MiniLabelPill(
                  label: 'Kat Sayısı: ${result.floorCount}',
                  bgColor: const Color(0xFFF1F5F9),
                  textColor: AppColors.primaryText,
                ),
              if (hasMetadata &&
                  result.uavtCode != null &&
                  result.uavtCode!.trim().isNotEmpty)
                _MiniLabelPill(
                  label: 'UAVT (Manuel): ${result.uavtCode!.trim()}',
                  bgColor: const Color(0xFFF1F5F9),
                  textColor: AppColors.secondaryText,
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (result.aiDetections.isEmpty)
            const _FindingTile(
              icon: Icons.verified_outlined,
              iconColor: Color(0xFF14532D),
              backgroundColor: Color(0xFFDCFCE7),
              textColor: Color(0xFF14532D),
              title: 'Belirgin Yapısal Çatlak Tespit Edilmedi',
              subtitle:
                  'Fotoğraflarda YOLOv8 tarafından yüksek riskli çatlak görülmedi.',
            )
          else
            ...result.aiDetections.map((det) {
              final severity = _severityColors(det.damageType);
              final photoTag = det.photoIndex != null
                  ? 'Fotoğraf #${det.photoIndex! + 1} • '
                  : '';
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _FindingTile(
                  icon: severity.icon,
                  iconColor: severity.iconColor,
                  backgroundColor: severity.tileBg,
                  textColor: severity.tileText,
                  title: det.damageType,
                  subtitle:
                      '${photoTag}YOLOv8 tespiti (%${det.confidencePercent} güven)',
                ),
              );
            }),
          const Divider(height: 20),
          const Text(
            'Akıllı Saha Anketi Yanıtları',
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: AppColors.primaryText,
            ),
          ),
          const SizedBox(height: 8),
          _SurveyAnswerRow(
            label: 'Kapı veya pencereler sıkışmış mı?',
            answer: survey.resolvedDoorJammed,
            isCritical: false,
          ),
          const SizedBox(height: 6),
          _SurveyAnswerRow(
            label: 'Demir donatı (inşaat demiri) görünüyor mu?',
            answer: survey.resolvedRebarVisible,
            isCritical: true,
          ),
          const SizedBox(height: 6),
          _SurveyAnswerRow(
            label: 'Duvarda çapraz (X şeklinde) çatlak var mı?',
            answer: survey.resolvedXCracks,
            isCritical: false,
          ),
          const SizedBox(height: 6),
          _SurveyAnswerRow(
            label: 'Binada gözle görülür eğilme var mı?',
            answer: survey.resolvedBuildingTilted,
            isCritical: true,
          ),
          if (survey.unsureCount >= 2) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.cautionAmberBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '${survey.unsureCount} soru "Emin Değilim" olarak işaretlendiğinden tedbirli değerlendirme uygulanmıştır.',
                style: const TextStyle(
                  fontSize: 12,
                  color: Color(0xFF92400E),
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildEngineerNoteCard(TriageResult result) {
    final name = result.engineerName?.trim() ?? 'İnşaat Mühendisi';
    final imo = result.engineerImoNo?.trim();
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFEFF6FF),
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        border: Border.all(color: const Color(0xFFBFDBFE)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.verified_rounded, color: Color(0xFF1E40AF), size: 20),
              SizedBox(width: 8),
              Text(
                'İnşaat Mühendisi Teknik Notu',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF1E40AF),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            result.engineerNote!.trim(),
            style: const TextStyle(
              fontSize: 13,
              color: Color(0xFF1E3A8A),
              height: 1.4,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            imo != null && imo.isNotEmpty ? '$name • $imo' : name,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: Color(0xFF1E40AF),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFieldNoteCard(TriageResult result) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFECFDF5),
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        border: Border.all(color: const Color(0xFFA7F3D0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.health_and_safety_rounded,
                color: Color(0xFF065F46),
                size: 20,
              ),
              SizedBox(width: 8),
              Text(
                'AFAD Saha Ekibi Notu',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF065F46),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            result.fieldNote!.trim(),
            style: const TextStyle(
              fontSize: 13,
              color: Color(0xFF064E3B),
              height: 1.4,
            ),
          ),
          if (result.fieldTeamName != null &&
              result.fieldTeamName!.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              result.fieldTeamName!.trim(),
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: Color(0xFF065F46),
              ),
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
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                  color: visuals.onContainerColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            result.recommendation,
            style: TextStyle(
              fontSize: 13.5,
              color: visuals.onContainerColor,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLegalDisclaimerCard() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFCBD5E1)),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.gavel_rounded,
            size: 19,
            color: AppColors.secondaryText,
          ),
          SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Yasal Uyarı — Ön Değerlendirme',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primaryText,
                  ),
                ),
                SizedBox(height: 3),
                Text(
                  'Bu sonuç yapay zekâ ve kullanıcı beyanına dayalı bir ön triyajdır; resmi yapısal güvenlik raporu yerine geçmez. Kaydın AFAD öncelik haritasında görünmesi için yetkili inşaat mühendisi onayı zorunludur.',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: AppColors.secondaryText,
                    height: 1.4,
                  ),
                ),
              ],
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
                          ? const Color(0xFFDCFCE7)
                          : AppColors.surface,
                      foregroundColor: _isSaved
                          ? const Color(0xFF14532D)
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
                                ? Icons.mark_email_read_outlined
                                : Icons.send_outlined,
                            size: 19,
                          ),
                    label: Text(
                      _isSaved ? 'Mühendise Gönderildi' : 'Mühendise Gönder',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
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
                    icon: const Icon(Icons.share_location, size: 19),
                    label: const Text(
                      'Konum ile Paylaş',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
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
        tileBg: const Color(0xFFFFEDEA).withValues(alpha: 0.7),
        tileText: const Color(0xFF690005),
        iconColor: AppColors.criticalRed,
        icon: Icons.dangerous,
      );
    }
    if (lower.contains('moderate') || lower.contains('crack')) {
      return _SeverityPalette(
        tileBg: const Color(0xFFFFEDE3).withValues(alpha: 0.8),
        tileText: const Color(0xFF6E3900),
        iconColor: AppColors.cautionAmber,
        icon: Icons.warning_amber_rounded,
      );
    }
    return const _SeverityPalette(
      tileBg: Color(0xFFF1F5F9),
      tileText: AppColors.primaryText,
      iconColor: Color(0xFF283044),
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

class _MiniLabelPill extends StatelessWidget {
  const _MiniLabelPill({
    required this.label,
    required this.bgColor,
    required this.textColor,
  });

  final String label;
  final Color bgColor;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: textColor,
        ),
      ),
    );
  }
}

class _SurveyAnswerRow extends StatelessWidget {
  const _SurveyAnswerRow({
    required this.label,
    required this.answer,
    required this.isCritical,
  });

  final String label;
  final SurveyAnswer answer;
  final bool isCritical;

  @override
  Widget build(BuildContext context) {
    late final Color bg;
    late final Color fg;
    switch (answer) {
      case SurveyAnswer.yes:
        bg = isCritical ? AppColors.criticalRedBg : AppColors.cautionAmberBg;
        fg = isCritical ? AppColors.criticalRed : const Color(0xFF92400E);
      case SurveyAnswer.unsure:
        bg = const Color(0xFFE2E8F0);
        fg = const Color(0xFF334155);
      case SurveyAnswer.no:
        bg = const Color(0xFFDCFCE7);
        fg = const Color(0xFF14532D);
    }

    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 12.5,
              color: AppColors.primaryText,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            answer.labelTr,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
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
          containerColor: Color(0xFFDCFCE7),
          onContainerColor: Color(0xFF14532D),
          bannerTitle: 'TRİYAJ KODU: YEŞİL',
          bannerSubtitle: 'Düşük Risk — Ön Değerlendirme Güvenli',
          icon: Icons.verified_user_outlined,
        );
    }
  }
}

class _SeverityPalette {
  const _SeverityPalette({
    required this.tileBg,
    required this.tileText,
    required this.iconColor,
    required this.icon,
  });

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
