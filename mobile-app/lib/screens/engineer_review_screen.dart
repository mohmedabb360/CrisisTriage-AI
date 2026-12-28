import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../models/triage_result.dart';
import '../services/api_service.dart';
import '../services/local_storage_service.dart';
import '../theme/app_theme.dart';
import '../widgets/annotated_photo_viewer.dart';
import '../widgets/report_badges.dart';

/// İnşaat Mühendisi için Dosya İnceleme ve nihai onay ekranı.
class EngineerReviewScreen extends StatefulWidget {
  const EngineerReviewScreen({
    super.key,
    required this.report,
    required this.engineerSession,
    required this.onReviewed,
  });

  final TriageResult report;
  final UserSession engineerSession;
  final ValueChanged<TriageResult> onReviewed;

  @override
  State<EngineerReviewScreen> createState() => _EngineerReviewScreenState();
}

class _EngineerReviewScreenState extends State<EngineerReviewScreen> {
  final _apiService = ApiService();
  final _storageService = LocalStorageService();
  late final TextEditingController _noteController;

  late String _selectedCode;
  int _selectedPhotoIndex = 0;
  bool _showBoxes = true;
  bool _highContrast = false;
  bool _mockSignatureChecked = true;
  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _selectedCode = widget.report.effectiveTriageCode;
    if (_selectedCode != 'RED' &&
        _selectedCode != 'YELLOW' &&
        _selectedCode != 'GREEN') {
      _selectedCode = 'YELLOW';
    }
    _noteController = TextEditingController(
      text: widget.report.engineerNote ?? '',
    );
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  List<ReportPhoto> _buildPhotos(TriageResult report) {
    if (report.photos.isNotEmpty) return report.photos;
    if (report.imagePath != null && report.imagePath!.isNotEmpty) {
      return [
        ReportPhoto(
          id: '${report.id}-legacy',
          localPath: report.imagePath,
          photoType: 'Bina Fotoğrafı',
          width: report.imageWidth,
          height: report.imageHeight,
          worstSeverity: report.effectiveTriageCode,
          detections: report.aiDetections,
        ),
      ];
    }
    return const [];
  }

  Future<void> _approveAndPublish() async {
    final note = _noteController.text.trim();
    if (note.isEmpty) {
      setState(() {
        _errorMessage = 'Lütfen kısa bir teknik inceleme notu girin.';
      });
      return;
    }
    if (!_mockSignatureChecked) {
      setState(() {
        _errorMessage =
            'Onaylamak için dijital onay (E-İmza Simülasyonu) kutusunu işaretleyin.';
      });
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    final now = DateTime.now();
    final imoNo = (widget.engineerSession.imoSicilNo?.trim().isNotEmpty == true)
        ? widget.engineerSession.imoSicilNo!.trim()
        : 'İMO-BELİRSİZ';
    final mockSignature =
        'MOCK-EIMZA|${widget.engineerSession.fullName}|$imoNo|${now.toIso8601String().substring(0, 10)}';

    TriageResult? updated;
    var syncedRemote = false;
    final token = widget.engineerSession.accessToken;

    if (token != null && token.isNotEmpty) {
      try {
        final serverResult = await _apiService.submitEngineerReview(
          reportId: widget.report.id,
          finalTriageCode: _selectedCode,
          engineerNote: note,
          accessToken: token,
          engineerSignatureMock: mockSignature,
        );
        updated = serverResult.copyWith(
          imagePath: widget.report.imagePath ?? serverResult.imagePath,
          photos: serverResult.photos.isNotEmpty
              ? serverResult.photos
              : widget.report.photos,
        );
        syncedRemote = true;
      } on ApiException catch (e) {
        if (e.statusCode == 403 || e.statusCode == 400) {
          if (!mounted) return;
          setState(() {
            _isSubmitting = false;
            _errorMessage = e.message;
          });
          return;
        }
        // Ağ hatasında yerel onaya düş.
      } catch (_) {
        // Ağ hatasında yerel onaya düş.
      }
    }

    updated ??= widget.report.copyWith(
      triageCode: _selectedCode,
      finalTriageCode: _selectedCode,
      aiTriageCode: widget.report.resolvedAiTriageCode,
      workflowStatus: WorkflowStatus.engineerConfirmed,
      engineerName: widget.engineerSession.fullName,
      engineerImoNo: imoNo,
      engineerNote: note,
      engineerSignatureMock: mockSignature,
      engineerReviewedAt: now,
    );

    await _storageService.saveInspectionResult(updated);

    if (!mounted) return;
    setState(() {
      _isSubmitting = false;
    });

    widget.onReviewed(updated);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          syncedRemote
              ? 'Dosya onaylandı ve AFAD öncelik haritasına eklendi.'
              : 'Dosya yerel olarak onaylandı (çevrimdışı mod).',
        ),
      ),
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final report = widget.report;
    final photos = _buildPhotos(report);
    final imoDisplay =
        widget.engineerSession.imoSicilNo?.trim().isNotEmpty == true
            ? widget.engineerSession.imoSicilNo!.trim()
            : 'Belirtilmedi';

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(context, report),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 480),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildSummaryCard(report),
                        const SizedBox(height: 14),
                        _buildPhotoInspectorCard(report, photos),
                        const SizedBox(height: 14),
                        _buildSurveyAndDetectionsCard(report),
                        const SizedBox(height: 14),
                        _buildDecisionFormCard(imoDisplay),
                        if (_errorMessage != null) ...[
                          const SizedBox(height: 12),
                          _buildErrorBanner(_errorMessage!),
                        ],
                        const SizedBox(height: 8),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            _buildBottomBar(),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context, TriageResult report) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: const BoxDecoration(
        color: AppColors.background,
        border: Border(bottom: BorderSide(color: Color(0xFFCBD5E1))),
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
                    child: Icon(Icons.arrow_back, size: 20),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Dosya İnceleme',
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primaryText,
                      ),
                    ),
                    Text(
                      report.displayTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.secondaryText,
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

  Widget _buildSummaryCard(TriageResult report) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              WorkflowStatusPill(status: report.workflowStatus),
              const Text(
                'AI Ön Değerlendirme:',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.secondaryText,
                ),
              ),
              TriageCodePill(code: report.resolvedAiTriageCode, compact: true),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 4,
            children: [
              if (report.floorCount != null)
                _MetaItem(
                  icon: Icons.layers_outlined,
                  text: '${report.floorCount} Kat',
                ),
              if (report.uavtCode != null && report.uavtCode!.trim().isNotEmpty)
                _MetaItem(
                  icon: Icons.qr_code_2_outlined,
                  text: 'UAVT: ${report.uavtCode}',
                ),
              if (report.hasLocation)
                _MetaItem(
                  icon: Icons.location_on_outlined,
                  text:
                      '${report.latitude!.toStringAsFixed(4)}, ${report.longitude!.toStringAsFixed(4)}',
                ),
              if (report.citizenName != null &&
                  report.citizenName!.trim().isNotEmpty)
                _MetaItem(
                  icon: Icons.person_outline_rounded,
                  text: report.citizenName!.trim(),
                ),
              if (report.citizenPhone != null &&
                  report.citizenPhone!.trim().isNotEmpty)
                _MetaItem(
                  icon: Icons.call_outlined,
                  text: report.citizenPhone!.trim(),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPhotoInspectorCard(
    TriageResult report,
    List<ReportPhoto> photos,
  ) {
    if (photos.isEmpty) {
      return Container(
        height: 140,
        decoration: _cardDecoration(),
        child: const Center(
          child: Text(
            'Bu dosyaya ait fotoğraf bulunamadı.',
            style: TextStyle(color: AppColors.secondaryText),
          ),
        ),
      );
    }

    final safeIndex = _selectedPhotoIndex.clamp(0, photos.length - 1);
    final activePhoto = photos[safeIndex];
    final activeDetections = activePhoto.detections.isNotEmpty
        ? activePhoto.detections
        : (photos.length == 1 ? report.aiDetections : <AiDetection>[]);
    final hasBboxes = activeDetections.any((d) => d.hasValidBbox);

    return Container(
      decoration: _cardDecoration(),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 245,
              child: GestureDetector(
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => FullscreenAnnotatedPhotoScreen(
                        localPath: activePhoto.localPath,
                        networkUrl: activePhoto.photoUrl,
                        detections: activeDetections,
                        imageWidth: activePhoto.width ?? report.imageWidth,
                        imageHeight: activePhoto.height ?? report.imageHeight,
                        initialShowBoxes: _showBoxes,
                        title: 'Fotoğraf ${safeIndex + 1}/${photos.length}',
                      ),
                    ),
                  );
                },
                child: AnnotatedPhotoCanvas(
                  localPath: activePhoto.localPath,
                  networkUrl: activePhoto.photoUrl,
                  detections: activeDetections,
                  imageWidth: activePhoto.width ?? report.imageWidth,
                  imageHeight: activePhoto.height ?? report.imageHeight,
                  showBoxes: _showBoxes && hasBboxes,
                  highContrast: _highContrast,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Wrap(
                spacing: 4,
                runSpacing: 4,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    '  ${safeIndex + 1}/${photos.length} • ${activePhoto.photoType}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.primaryText,
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextButton.icon(
                        onPressed: () =>
                            setState(() => _highContrast = !_highContrast),
                        style: TextButton.styleFrom(
                          foregroundColor: _highContrast
                              ? const Color(0xFF1E40AF)
                              : AppColors.primaryText,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          minimumSize: const Size(0, 34),
                        ),
                        icon: const Icon(Icons.contrast_rounded, size: 16),
                        label: const Text(
                          'Kontrast',
                          style: TextStyle(fontSize: 12),
                        ),
                      ),
                      if (hasBboxes)
                        TextButton.icon(
                          onPressed: () =>
                              setState(() => _showBoxes = !_showBoxes),
                          style: TextButton.styleFrom(
                            foregroundColor: AppColors.emergencyRed,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            minimumSize: const Size(0, 34),
                          ),
                          icon: Icon(
                            _showBoxes
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                            size: 16,
                          ),
                          label: const Text(
                            'Kutular',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                      IconButton(
                        tooltip: 'Büyüt',
                        visualDensity: VisualDensity.compact,
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => FullscreenAnnotatedPhotoScreen(
                                localPath: activePhoto.localPath,
                                networkUrl: activePhoto.photoUrl,
                                detections: activeDetections,
                                imageWidth:
                                    activePhoto.width ?? report.imageWidth,
                                imageHeight:
                                    activePhoto.height ?? report.imageHeight,
                                initialShowBoxes: _showBoxes,
                                title:
                                    'Fotoğraf ${safeIndex + 1}/${photos.length}',
                              ),
                            ),
                          );
                        },
                        icon: const Icon(Icons.zoom_in_rounded, size: 20),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (photos.length > 1)
              SizedBox(
                height: 66,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(12, 2, 12, 10),
                  itemCount: photos.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, idx) {
                    final item = photos[idx];
                    final selected = idx == safeIndex;
                    final hasLocal = item.localPath != null &&
                        item.localPath!.isNotEmpty &&
                        File(item.localPath!).existsSync();
                    return GestureDetector(
                      onTap: () => setState(() => _selectedPhotoIndex = idx),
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
                                      '#${idx + 1}',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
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
          ],
        ),
      ),
    );
  }

  Widget _buildSurveyAndDetectionsCard(TriageResult report) {
    final survey = report.surveySummary;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'AI Tespitleri ve Anket Yanıtları',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: AppColors.primaryText,
            ),
          ),
          const SizedBox(height: 8),
          if (report.aiDetections.isEmpty)
            const Text(
              'YOLOv8 modeli kritik çatlak tespit etmedi.',
              style: TextStyle(fontSize: 12.5, color: AppColors.secondaryText),
            )
          else
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: report.aiDetections.map((d) {
                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFCBD5E1)),
                  ),
                  child: Text(
                    '${d.damageType} %${d.confidencePercent}',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.primaryText,
                    ),
                  ),
                );
              }).toList(),
            ),
          const Divider(height: 18),
          _SurveyLine(
            label: 'Kapı/pencere sıkışması',
            answer: survey.resolvedDoorJammed,
          ),
          const SizedBox(height: 5),
          _SurveyLine(
            label: 'Demir donatı görünürlüğü (KRİTİK)',
            answer: survey.resolvedRebarVisible,
          ),
          const SizedBox(height: 5),
          _SurveyLine(
            label: 'Çapraz (X) çatlak',
            answer: survey.resolvedXCracks,
          ),
          const SizedBox(height: 5),
          _SurveyLine(
            label: 'Binada eğilme (KRİTİK)',
            answer: survey.resolvedBuildingTilted,
          ),
        ],
      ),
    );
  }

  Widget _buildDecisionFormCard(String imoDisplay) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Nihai Mühendis Kararı',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AppColors.primaryText,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Yapay zekâ önerisini onaylayın veya teknik değerlendirmenize göre değiştirin.',
            style: TextStyle(
              fontSize: 12,
              color: AppColors.secondaryText,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _DecisionOptionCard(
                label: 'YEŞİL',
                sublabel: 'Güvenli',
                code: 'GREEN',
                selected: _selectedCode == 'GREEN',
                color: AppColors.safeGreen,
                bgColor: AppColors.safeGreenBg,
                onTap: () => setState(() => _selectedCode = 'GREEN'),
              ),
              const SizedBox(width: 8),
              _DecisionOptionCard(
                label: 'SARI',
                sublabel: 'Orta Risk',
                code: 'YELLOW',
                selected: _selectedCode == 'YELLOW',
                color: AppColors.cautionAmber,
                bgColor: AppColors.cautionAmberBg,
                onTap: () => setState(() => _selectedCode = 'YELLOW'),
              ),
              const SizedBox(width: 8),
              _DecisionOptionCard(
                label: 'KIRMIZI',
                sublabel: 'Kritik',
                code: 'RED',
                selected: _selectedCode == 'RED',
                color: AppColors.criticalRed,
                bgColor: AppColors.criticalRedBg,
                onTap: () => setState(() => _selectedCode = 'RED'),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Text(
            'Teknik İnceleme Notu',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppColors.primaryText,
            ),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: _noteController,
            maxLines: 3,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              hintText:
                  'Örn: Zemin kat kolonunda paspayı dökülmesi mevcut, acil saha incelemesi gerekir.',
              filled: true,
              fillColor: AppColors.background,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(
                  color: AppColors.emergencyRed,
                  width: 1.6,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFEFF6FF),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFBFDBFE)),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.badge_outlined,
                  size: 18,
                  color: Color(0xFF1E40AF),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Onaylayan: ${widget.engineerSession.fullName} • $imoDisplay',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF1E3A8A),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          CheckboxListTile(
            value: _mockSignatureChecked,
            onChanged: (val) =>
                setState(() => _mockSignatureChecked = val ?? false),
            dense: true,
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            activeColor: AppColors.emergencyRed,
            title: const Text(
              'İMO Sicil No ile Dijital Onay (E-İmza Simülasyonu)',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AppColors.primaryText,
              ),
            ),
            subtitle: const Text(
              'Not: Bu işlem mezuniyet projesi kapsamında simülasyon (Mock) olarak çalışır.',
              style: TextStyle(fontSize: 11, color: AppColors.secondaryText),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorBanner(String message) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.criticalRedBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: AppColors.criticalRed.withValues(alpha: 0.4),
        ),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: AppColors.criticalRed),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                fontSize: 12.5,
                color: AppColors.criticalRed,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: Color(0xFFCBD5E1))),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton.icon(
              onPressed: _isSubmitting ? null : _approveAndPublish,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.emergencyRed,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: _isSubmitting
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2.4,
                      ),
                    )
                  : const Icon(Icons.verified_rounded, size: 20),
              label: Text(
                _isSubmitting
                    ? 'Onaylanıyor...'
                    : 'Onayla ve Öncelik Haritasına Ekle',
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  BoxDecoration _cardDecoration() {
    return BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppTheme.cardRadius),
      border: Border.all(color: const Color(0xFFCBD5E1)),
      boxShadow: [
        BoxShadow(
          color: AppColors.primaryText.withValues(alpha: 0.05),
          blurRadius: 8,
          offset: const Offset(0, 2),
        ),
      ],
    );
  }
}

class _MetaItem extends StatelessWidget {
  const _MetaItem({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: AppColors.secondaryText),
        const SizedBox(width: 4),
        Text(
          text,
          style: const TextStyle(
            fontSize: 12,
            color: AppColors.secondaryText,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

class _SurveyLine extends StatelessWidget {
  const _SurveyLine({required this.label, required this.answer});

  final String label;
  final SurveyAnswer answer;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(fontSize: 12.5, color: AppColors.primaryText),
          ),
        ),
        Text(
          answer.labelTr,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: answer == SurveyAnswer.yes
                ? AppColors.criticalRed
                : (answer == SurveyAnswer.unsure
                    ? AppColors.cautionAmber
                    : AppColors.safeGreen),
          ),
        ),
      ],
    );
  }
}

class _DecisionOptionCard extends StatelessWidget {
  const _DecisionOptionCard({
    required this.label,
    required this.sublabel,
    required this.code,
    required this.selected,
    required this.color,
    required this.bgColor,
    required this.onTap,
  });

  final String label;
  final String sublabel;
  final String code;
  final bool selected;
  final Color color;
  final Color bgColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Material(
        color: selected ? color : bgColor,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: selected ? color : color.withValues(alpha: 0.4),
                width: selected ? 2 : 1,
              ),
            ),
            child: Column(
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: selected ? Colors.white : color,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  sublabel,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: selected ? Colors.white : color,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
