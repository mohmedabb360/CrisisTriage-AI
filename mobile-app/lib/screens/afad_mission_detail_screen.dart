import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/triage_result.dart';
import '../services/api_service.dart';
import '../services/local_storage_service.dart';
import '../theme/app_theme.dart';
import '../widgets/annotated_photo_viewer.dart';
import '../widgets/report_badges.dart';

/// AFAD / Saha Ekibi için görev detayı, yol tarifi, arama ve durum güncelleme ekranı.
class AfadMissionDetailScreen extends StatefulWidget {
  const AfadMissionDetailScreen({
    super.key,
    required this.mission,
    required this.afadSession,
    required this.onUpdated,
  });

  final TriageResult mission;
  final UserSession afadSession;
  final ValueChanged<TriageResult> onUpdated;

  @override
  State<AfadMissionDetailScreen> createState() =>
      _AfadMissionDetailScreenState();
}

class _AfadMissionDetailScreenState extends State<AfadMissionDetailScreen> {
  final _apiService = ApiService();
  final _storageService = LocalStorageService();
  late final TextEditingController _fieldNoteController;

  late TriageResult _mission = widget.mission;
  int _selectedPhotoIndex = 0;
  bool _showBoxes = true;
  bool _isUpdating = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _fieldNoteController = TextEditingController(
      text: widget.mission.fieldNote ?? '',
    );
  }

  @override
  void dispose() {
    _fieldNoteController.dispose();
    super.dispose();
  }

  List<ReportPhoto> _buildPhotos(TriageResult item) {
    if (item.photos.isNotEmpty) return item.photos;
    if (item.imagePath != null && item.imagePath!.isNotEmpty) {
      return [
        ReportPhoto(
          id: '${item.id}-legacy',
          localPath: item.imagePath,
          photoType: 'Bina Fotoğrafı',
          width: item.imageWidth,
          height: item.imageHeight,
          worstSeverity: item.effectiveTriageCode,
          detections: item.aiDetections,
        ),
      ];
    }
    return const [];
  }

  Future<void> _openDirections() async {
    if (!_mission.hasLocation) return;
    final lat = _mission.latitude!;
    final lng = _mission.longitude!;
    final uri = Uri.parse(
      'https://www.google.com/maps/dir/?api=1&destination=$lat,$lng',
    );
    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Harita uygulaması açılamadı.'),
          ),
        );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Yol tarifi bağlantısı açılamadı.'),
        ),
      );
    }
  }

  Future<void> _callCitizen() async {
    final phone = _mission.citizenPhone?.trim() ?? '';
    if (phone.isEmpty) return;
    final cleaned = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    final uri = Uri(scheme: 'tel', path: cleaned);
    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Telefon arama ekranı açılamadı.'),
          ),
        );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Vatandaş araması başlatılamadı.'),
        ),
      );
    }
  }

  Future<void> _updateStatus(String targetStatus) async {
    if (_isUpdating) return;
    FocusScope.of(context).unfocus();

    setState(() {
      _isUpdating = true;
      _errorMessage = null;
    });

    final note = _fieldNoteController.text.trim();
    TriageResult? updated;
    var syncedRemote = false;
    final token = widget.afadSession.accessToken;

    if (token != null && token.isNotEmpty) {
      try {
        final serverItem = await _apiService.updateFieldStatus(
          reportId: _mission.id,
          workflowStatus: targetStatus,
          accessToken: token,
          fieldNote: note,
        );
        updated = serverItem.copyWith(
          imagePath: _mission.imagePath ?? serverItem.imagePath,
          photos: serverItem.photos.isNotEmpty
              ? serverItem.photos
              : _mission.photos,
        );
        syncedRemote = true;
      } on ApiException catch (e) {
        if (e.statusCode == 400 || e.statusCode == 403) {
          if (!mounted) return;
          setState(() {
            _isUpdating = false;
            _errorMessage = e.message;
          });
          return;
        }
      } catch (_) {
        // Çevrimdışı yerel güncellemeye düş.
      }
    }

    updated ??= _mission.copyWith(
      workflowStatus: targetStatus,
      fieldTeamName: widget.afadSession.fullName,
      fieldNote: note.isNotEmpty ? note : _mission.fieldNote,
      fieldUpdatedAt: DateTime.now(),
    );

    await _storageService.saveInspectionResult(updated);

    if (!mounted) return;
    setState(() {
      _isUpdating = false;
      _mission = updated!;
    });
    widget.onUpdated(updated);

    final statusLabel = WorkflowStatus.labelTr(targetStatus);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          syncedRemote
              ? 'Görev durumu güncellendi: $statusLabel'
              : 'Durum yerel olarak güncellendi (çevrimdışı): $statusLabel',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final photos = _buildPhotos(_mission);
    final hasPhone =
        _mission.citizenPhone != null && _mission.citizenPhone!.trim().isNotEmpty;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(context),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 480),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildStatusCard(),
                        const SizedBox(height: 12),
                        _buildQuickActionsRow(hasPhone),
                        const SizedBox(height: 14),
                        _buildEngineerDecisionCard(),
                        const SizedBox(height: 14),
                        _buildPhotoGalleryCard(photos),
                        const SizedBox(height: 14),
                        _buildBuildingDetailsCard(),
                        const SizedBox(height: 14),
                        _buildFieldUpdateCard(),
                        if (_errorMessage != null) ...[
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppColors.criticalRedBg,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: AppColors.criticalRed
                                    .withValues(alpha: 0.4),
                              ),
                            ),
                            child: Text(
                              _errorMessage!,
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: AppColors.criticalRed,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 12),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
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
                      'Görev Detayı',
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primaryText,
                      ),
                    ),
                    Text(
                      _mission.displayTitle,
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

  Widget _buildStatusCard() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: _cardDecoration(),
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          TriageCodePill(code: _mission.effectiveTriageCode),
          WorkflowStatusPill(status: _mission.workflowStatus),
          if (_mission.finalTriageCode != null &&
              _mission.finalTriageCode != _mission.resolvedAiTriageCode)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                'AI Ön Kararı: ${_mission.resolvedAiTriageCode}',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: AppColors.secondaryText,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildQuickActionsRow(bool hasPhone) {
    return Row(
      children: [
        Expanded(
          child: SizedBox(
            height: 48,
            child: ElevatedButton.icon(
              onPressed: _mission.hasLocation ? _openDirections : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF1D4ED8),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: const Icon(Icons.directions_rounded, size: 20),
              label: const Text(
                'Yol Tarifi Al',
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: SizedBox(
            height: 48,
            child: OutlinedButton.icon(
              onPressed: hasPhone ? _callCitizen : null,
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.safeGreen,
                side: BorderSide(
                  color: hasPhone
                      ? AppColors.safeGreen
                      : const Color(0xFFCBD5E1),
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: const Icon(Icons.call_rounded, size: 19),
              label: const Text(
                'Vatandaşı Ara',
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildEngineerDecisionCard() {
    final engName = _mission.engineerName?.trim() ?? 'Yetkili İnşaat Mühendisi';
    final engImo = _mission.engineerImoNo?.trim();
    final engNote = _mission.engineerNote?.trim();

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
                'Mühendis Kararı ve Teknik Not',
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
            engNote != null && engNote.isNotEmpty
                ? engNote
                : 'Ek teknik not girilmemiş.',
            style: const TextStyle(
              fontSize: 13,
              color: Color(0xFF1E3A8A),
              height: 1.4,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            engImo != null && engImo.isNotEmpty
                ? '$engName • $engImo'
                : engName,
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

  Widget _buildPhotoGalleryCard(List<ReportPhoto> photos) {
    if (photos.isEmpty) {
      return Container(
        height: 130,
        decoration: _cardDecoration(),
        child: const Center(
          child: Text(
            'Fotoğraf kaydı bulunmuyor.',
            style: TextStyle(color: AppColors.secondaryText),
          ),
        ),
      );
    }

    final safeIndex = _selectedPhotoIndex.clamp(0, photos.length - 1);
    final activePhoto = photos[safeIndex];
    final activeDetections = activePhoto.detections.isNotEmpty
        ? activePhoto.detections
        : (photos.length == 1 ? _mission.aiDetections : <AiDetection>[]);
    final hasBboxes = activeDetections.any((d) => d.hasValidBbox);

    return Container(
      decoration: _cardDecoration(),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        child: Column(
          children: [
            SizedBox(
              height: 220,
              child: GestureDetector(
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => FullscreenAnnotatedPhotoScreen(
                        localPath: activePhoto.localPath,
                        networkUrl: activePhoto.photoUrl,
                        detections: activeDetections,
                        imageWidth: activePhoto.width ?? _mission.imageWidth,
                        imageHeight: activePhoto.height ?? _mission.imageHeight,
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
                  imageWidth: activePhoto.width ?? _mission.imageWidth,
                  imageHeight: activePhoto.height ?? _mission.imageHeight,
                  showBoxes: _showBoxes && hasBboxes,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${safeIndex + 1}/${photos.length} • ${activePhoto.photoType}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (hasBboxes)
                    TextButton.icon(
                      onPressed: () => setState(() => _showBoxes = !_showBoxes),
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.emergencyRed,
                        minimumSize: const Size(0, 32),
                      ),
                      icon: Icon(
                        _showBoxes
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        size: 16,
                      ),
                      label: Text(
                        _showBoxes ? 'Gizle' : 'Kutular',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                ],
              ),
            ),
            if (photos.length > 1)
              SizedBox(
                height: 62,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                  itemCount: photos.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (_, idx) {
                    final item = photos[idx];
                    final selected = idx == safeIndex;
                    final hasLocal = item.localPath != null &&
                        item.localPath!.isNotEmpty &&
                        File(item.localPath!).existsSync();
                    return GestureDetector(
                      onTap: () => setState(() => _selectedPhotoIndex = idx),
                      child: Container(
                        width: 52,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: selected
                                ? AppColors.emergencyRed
                                : const Color(0xFFCBD5E1),
                            width: selected ? 2 : 1,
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

  Widget _buildBuildingDetailsCard() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Bina ve Başvuru Bilgileri',
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              color: AppColors.primaryText,
            ),
          ),
          const SizedBox(height: 8),
          _InfoLine(label: 'Bina / Adres', value: _mission.displayTitle),
          if (_mission.floorCount != null)
            _InfoLine(label: 'Kat Sayısı', value: '${_mission.floorCount}'),
          if (_mission.uavtCode != null && _mission.uavtCode!.trim().isNotEmpty)
            _InfoLine(
              label: 'UAVT (Manuel)',
              value: _mission.uavtCode!.trim(),
            ),
          if (_mission.hasLocation)
            _InfoLine(
              label: 'GPS',
              value:
                  '${_mission.latitude!.toStringAsFixed(5)}, ${_mission.longitude!.toStringAsFixed(5)}',
            ),
          if (_mission.citizenName != null &&
              _mission.citizenName!.trim().isNotEmpty)
            _InfoLine(
              label: 'Başvuran',
              value: _mission.citizenName!.trim(),
            ),
          if (_mission.citizenPhone != null &&
              _mission.citizenPhone!.trim().isNotEmpty)
            _InfoLine(
              label: 'Telefon',
              value: _mission.citizenPhone!.trim(),
            ),
        ],
      ),
    );
  }

  Widget _buildFieldUpdateCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Saha Durumu Güncelle',
            style: TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w700,
              color: AppColors.primaryText,
            ),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: _fieldNoteController,
            maxLines: 3,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              hintText:
                  'Saha gözlemi ve alınan önlemleri yazın (örn: çevre şeridi çekildi, tahliye sağlandı)...',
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
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 46,
                  child: OutlinedButton.icon(
                    onPressed: _isUpdating
                        ? null
                        : () => _updateStatus(WorkflowStatus.fieldInProgress),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF9A3412),
                      side: const BorderSide(color: Color(0xFFF97316)),
                      backgroundColor: _mission.isFieldInProgress
                          ? const Color(0xFFFFF7ED)
                          : AppColors.surface,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    icon: const Icon(Icons.local_shipping_outlined, size: 18),
                    label: const Text(
                      'Yola Çıkıldı',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SizedBox(
                  height: 46,
                  child: ElevatedButton.icon(
                    onPressed: _isUpdating
                        ? null
                        : () => _updateStatus(WorkflowStatus.fieldCompleted),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.safeGreen,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    icon: const Icon(Icons.task_alt_rounded, size: 18),
                    label: const Text(
                      'İnceleme Tamamlandı',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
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

class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 105,
            child: Text(
              '$label:',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.secondaryText,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
                color: AppColors.primaryText,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
