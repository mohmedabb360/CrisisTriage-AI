import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../models/triage_result.dart';
import '../services/api_service.dart';
import '../services/edge_yolo_service.dart';
import '../services/local_storage_service.dart';
import '../services/location_service.dart';
import '../services/offline_queue_service.dart';
import '../theme/app_theme.dart';
import '../widgets/photo_guide_sheet.dart';
import 'result_screen.dart';

class _DraftPhoto {
  _DraftPhoto({
    required this.file,
  });

  final File file;
  String photoType = 'Kolon / Taşıyıcı';
  String caption = '';
}

/// CrisisTriage-AI hasar analizi ekranı (v3.0 — rehber, çoklu fotoğraf, 3 seçenekli anket).
class AssessmentScreen extends StatefulWidget {
  const AssessmentScreen({
    super.key,
    required this.onBackToHome,
    required this.onAnalysisCompleted,
    this.accessToken,
    this.citizenName,
    this.citizenPhone,
  });

  final VoidCallback onBackToHome;
  final ValueChanged<TriageResult> onAnalysisCompleted;
  final String? accessToken;
  final String? citizenName;
  final String? citizenPhone;

  @override
  State<AssessmentScreen> createState() => _AssessmentScreenState();
}

class _AssessmentScreenState extends State<AssessmentScreen> {
  static const int _maxPhotos = 15;
  static const int _warnPhotoThreshold = 10;
  static const List<String> _photoTypes = [
    'Kolon / Taşıyıcı',
    'Çatlak / Hasar',
    'Dış Cephe',
    'Diğer',
  ];

  final _picker = ImagePicker();
  final _apiService = ApiService();
  final _edgeYoloService = EdgeYoloService.instance;
  final _offlineQueue = OfflineQueueService();
  final _storageService = LocalStorageService();
  final _locationService = LocationService();

  final _buildingLabelController = TextEditingController();
  final _floorCountController = TextEditingController();
  final _uavtController = TextEditingController();

  final List<_DraftPhoto> _photos = [];
  double? _latitude;
  double? _longitude;
  bool _isFetchingLocation = false;

  SurveyAnswer _doorJammed = SurveyAnswer.no;
  SurveyAnswer _rebarVisible = SurveyAnswer.no;
  SurveyAnswer _xCracks = SurveyAnswer.no;
  SurveyAnswer _buildingTilted = SurveyAnswer.no;

  bool _isAnalyzing = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _maybeShowPhotoGuideOnEntry();
    });
  }

  @override
  void dispose() {
    _buildingLabelController.dispose();
    _floorCountController.dispose();
    _uavtController.dispose();
    super.dispose();
  }

  Future<void> _maybeShowPhotoGuideOnEntry() async {
    final shouldShow = await _storageService.shouldShowPhotoGuide();
    if (!mounted || !shouldShow) return;
    await showPhotoGuideSheet(context, showDontShowAgain: true);
  }

  int get _unsureCount {
    var count = 0;
    if (_doorJammed == SurveyAnswer.unsure) count++;
    if (_rebarVisible == SurveyAnswer.unsure) count++;
    if (_xCracks == SurveyAnswer.unsure) count++;
    if (_buildingTilted == SurveyAnswer.unsure) count++;
    return count;
  }

  Future<void> _fetchLocation() async {
    if (_isFetchingLocation) return;

    setState(() {
      _isFetchingLocation = true;
    });

    final result = await _locationService.getCurrentLocation();

    if (!mounted) return;

    setState(() {
      _isFetchingLocation = false;
      if (result.isSuccess) {
        _latitude = result.latitude;
        _longitude = result.longitude;
      }
    });

    if (result.isSuccess) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('GPS konumu başarıyla eklendi.'),
        ),
      );
    } else if (result.errorMessage != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(result.errorMessage!)),
      );
    }
  }

  Future<void> _addPhotoFromCamera() async {
    if (_photos.length >= _maxPhotos) {
      _showMaxPhotosSnack();
      return;
    }

    try {
      final picked = await _picker.pickImage(
        source: ImageSource.camera,
        maxWidth: 1280,
        imageQuality: 78,
      );
      if (picked == null || !mounted) return;
      setState(() {
        _photos.add(_DraftPhoto(file: File(picked.path)));
        _errorMessage = null;
      });
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Kamera ile fotoğraf çekilirken bir hata oluştu.'),
        ),
      );
    }
  }

  Future<void> _addPhotosFromGallery() async {
    if (_photos.length >= _maxPhotos) {
      _showMaxPhotosSnack();
      return;
    }

    try {
      final pickedList = await _picker.pickMultiImage(
        maxWidth: 1280,
        imageQuality: 78,
      );
      if (pickedList.isEmpty || !mounted) return;

      final remaining = _maxPhotos - _photos.length;
      final toAdd = pickedList.take(remaining).toList();
      final skipped = pickedList.length - toAdd.length;

      setState(() {
        for (final item in toAdd) {
          _photos.add(_DraftPhoto(file: File(item.path)));
        }
        _errorMessage = null;
      });

      if (skipped > 0 && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'En fazla $_maxPhotos fotoğraf eklenebilir. $skipped fotoğraf atlandı.',
            ),
          ),
        );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Galeriden fotoğraf seçilirken bir hata oluştu.'),
        ),
      );
    }
  }

  void _showMaxPhotosSnack() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Tek raporda en fazla $_maxPhotos fotoğraf eklenebilir.'),
      ),
    );
  }

  Future<void> _editPhotoCaption(int index) async {
    final controller = TextEditingController(text: _photos[index].caption);
    final updated = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Fotoğraf #${index + 1} Açıklaması'),
        content: TextField(
          controller: controller,
          maxLines: 2,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            hintText: 'Örn: Zemin kat güney köşe kolonu',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('İptal'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(dialogContext).pop(controller.text.trim()),
            child: const Text('Kaydet'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (updated == null || !mounted) return;
    setState(() {
      _photos[index].caption = updated;
    });
  }

  Future<void> _analyze() async {
    if (_photos.isEmpty) {
      setState(() {
        _errorMessage = 'Lütfen analiz için en az bir bina fotoğrafı ekleyin.';
      });
      return;
    }

    FocusScope.of(context).unfocus();

    setState(() {
      _isAnalyzing = true;
      _errorMessage = null;
    });

    try {
      final label = _buildingLabelController.text.trim();
      final floorCount = int.tryParse(_floorCountController.text.trim());
      final uavt = _uavtController.text.trim();
      final uploadItems = _photos
          .map(
            (p) => PhotoUploadItem(
              file: p.file,
              photoType: p.photoType,
              caption: p.caption.trim().isEmpty ? null : p.caption.trim(),
            ),
          )
          .toList();

      TriageResult? result;
      String? offlineNotice;
      final online = await _offlineQueue.isOnline();

      if (online) {
        try {
          result = await _apiService.analyzeBuildingMulti(
            photos: uploadItems,
            doorJammed: _doorJammed,
            rebarVisible: _rebarVisible,
            xCracks: _xCracks,
            buildingTilted: _buildingTilted,
            buildingLabel: label.isEmpty ? null : label,
            floorCount:
                (floorCount != null && floorCount > 0) ? floorCount : null,
            uavtCode: uavt.isEmpty ? null : uavt,
            latitude: _latitude,
            longitude: _longitude,
            accessToken: widget.accessToken,
          );
        } on ApiException catch (e) {
          if (e.statusCode != null) {
            rethrow;
          }
          // Ağ/sunucu hatası: cihaz içi YOLOv8'e düş.
          result = await _edgeYoloService.analyzeOffline(
            photos: uploadItems,
            doorJammed: _doorJammed,
            rebarVisible: _rebarVisible,
            xCracks: _xCracks,
            buildingTilted: _buildingTilted,
            buildingLabel: label.isEmpty ? null : label,
            floorCount:
                (floorCount != null && floorCount > 0) ? floorCount : null,
            uavtCode: uavt.isEmpty ? null : uavt,
            latitude: _latitude,
            longitude: _longitude,
            citizenName: widget.citizenName,
            citizenPhone: widget.citizenPhone,
          );
          offlineNotice =
              'Sunucuya ulaşılamadı — cihaz içi YOLOv8 ile çevrimdışı analiz tamamlandı.';
        }
      } else {
        result = await _edgeYoloService.analyzeOffline(
          photos: uploadItems,
          doorJammed: _doorJammed,
          rebarVisible: _rebarVisible,
          xCracks: _xCracks,
          buildingTilted: _buildingTilted,
          buildingLabel: label.isEmpty ? null : label,
          floorCount:
              (floorCount != null && floorCount > 0) ? floorCount : null,
          uavtCode: uavt.isEmpty ? null : uavt,
          latitude: _latitude,
          longitude: _longitude,
          citizenName: widget.citizenName,
          citizenPhone: widget.citizenPhone,
        );
        offlineNotice =
            'Çevrimdışı mod: Cihaz içi YOLOv8 analizi tamamlandı. İnternet gelince otomatik gönderilecek.';
      }

      if (widget.citizenName != null || widget.citizenPhone != null) {
        result = result.copyWith(
          citizenName: widget.citizenName,
          citizenPhone: widget.citizenPhone,
        );
      }

      if (offlineNotice != null) {
        await _storageService.saveInspectionResult(result);
        await _offlineQueue.enqueueReport(result);
        widget.onAnalysisCompleted(result);
      }

      if (!mounted) return;
      if (offlineNotice != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(offlineNotice)),
        );
      }
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ResultScreen(
            result: result!,
            isAlreadySaved: false,
            accessToken: widget.accessToken,
            onReportSaved: () => widget.onAnalysisCompleted(result!),
            onReturnToHome: widget.onBackToHome,
          ),
        ),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Beklenmeyen bir hata oluştu. Lütfen tekrar deneyin.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isAnalyzing = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            _buildTopHeader(),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 480),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildBuildingInfoCard(),
                        const SizedBox(height: 16),
                        _buildPhotoStepCard(),
                        const SizedBox(height: 16),
                        _buildSurveyStepCard(),
                        if (_errorMessage != null) ...[
                          const SizedBox(height: 16),
                          _buildErrorBanner(_errorMessage!),
                        ],
                        const SizedBox(height: 8),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            _buildBottomActionBar(),
          ],
        ),
      ),
    );
  }

  Widget _buildTopHeader() {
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
                  onTap: widget.onBackToHome,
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
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Yeni Hasar Tespiti',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primaryText,
                      ),
                    ),
                    Text(
                      'Çoklu fotoğraf ve 3 seçenekli anket',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: Color(0xFF283044),
                      ),
                    ),
                  ],
                ),
              ),
              TextButton.icon(
                onPressed: () =>
                    showPhotoGuideSheet(context, showDontShowAgain: true),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.emergencyRed,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                icon: const Icon(Icons.help_outline_rounded, size: 18),
                label: const Text(
                  'Rehber',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBuildingInfoCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Bina ve Konum Bilgileri',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primaryText,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: _isFetchingLocation ? null : _fetchLocation,
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.emergencyRed,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  minimumSize: const Size(0, 34),
                ),
                icon: _isFetchingLocation
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.emergencyRed,
                        ),
                      )
                    : const Icon(Icons.my_location, size: 16),
                label: Text(
                  _isFetchingLocation ? 'Alınıyor...' : 'GPS Al',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          TextField(
            controller: _buildingLabelController,
            textCapitalization: TextCapitalization.words,
            decoration: _inputDecoration(
              hintText: 'Bina adı veya adres (örn. Atatürk Blv. No:42)',
              prefixIcon: Icons.location_on_outlined,
            ),
          ),
          const SizedBox(height: 6),
          Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(top: 6, bottom: 2),
              initiallyExpanded: false,
              title: const Text(
                'Ek Bina Bilgileri (İsteğe Bağlı)',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.secondaryText,
                ),
              ),
              children: [
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: _floorCountController,
                        keyboardType: TextInputType.number,
                        decoration: _inputDecoration(
                          hintText: 'Kat (Örn: 5)',
                          prefixIcon: Icons.layers_outlined,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 3,
                      child: TextField(
                        controller: _uavtController,
                        keyboardType: TextInputType.number,
                        decoration: _inputDecoration(
                          hintText: 'UAVT Kodu',
                          prefixIcon: Icons.qr_code_2_outlined,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'UAVT kodu yalnızca belgeleme amaçlı manuel girilir.',
                    style: TextStyle(
                      fontSize: 11,
                      color: AppColors.secondaryText,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (_latitude != null && _longitude != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFFDCFCE7),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.gps_fixed,
                    size: 14,
                    color: Color(0xFF14532D),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'GPS: ${_latitude!.toStringAsFixed(5)}, ${_longitude!.toStringAsFixed(5)}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF14532D),
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(width: 6),
                  GestureDetector(
                    onTap: () {
                      setState(() {
                        _latitude = null;
                        _longitude = null;
                      });
                    },
                    child: const Icon(
                      Icons.close,
                      size: 15,
                      color: Color(0xFF14532D),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPhotoStepCard() {
    final showLongWarning = _photos.length >= _warnPhotoThreshold;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  '1. Bina Fotoğrafları',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primaryText,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: _photos.isNotEmpty
                      ? const Color(0xFFDCFCE7)
                      : const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${_photos.length} / $_maxPhotos',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: _photos.isNotEmpty
                        ? const Color(0xFF14532D)
                        : AppColors.secondaryText,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerLeft,
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => showPhotoGuideSheet(context, showDontShowAgain: true),
              child: const Padding(
                padding: EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.menu_book_outlined,
                      size: 16,
                      color: AppColors.emergencyRed,
                    ),
                    SizedBox(width: 5),
                    Text(
                      'Nasıl Çekilir? / Rehberi Aç',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.emergencyRed,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.border),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _InlinePhotoTip(
                  dotColor: Color(0xFF15803D),
                  label: 'Çekin:',
                  text: 'Kolon, kiriş, X çatlak, görünür demir, dış cephe',
                ),
                SizedBox(height: 4),
                _InlinePhotoTip(
                  dotColor: AppColors.criticalRed,
                  label: 'Kaçının:',
                  text: 'Boya/sıva çatlağı, dağınık eşya, karanlık/bulanık kare',
                ),
                SizedBox(height: 4),
                _InlinePhotoTip(
                  dotColor: Color(0xFF1D4ED8),
                  label: 'Teknik:',
                  text: '1.5–2 m genel + yakın çekim, dik açı, gerekirse flaş',
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          if (showLongWarning) ...[
            Container(
              padding: const EdgeInsets.all(10),
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(
                color: AppColors.cautionAmberBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: AppColors.cautionAmber.withValues(alpha: 0.4),
                ),
              ),
              child: const Row(
                children: [
                  Icon(
                    Icons.schedule_rounded,
                    size: 18,
                    color: Color(0xFF92400E),
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '10\'dan fazla fotoğraf eklendi. Yapay zekâ analizi biraz daha uzun sürebilir.',
                      style: TextStyle(
                        fontSize: 12,
                        color: Color(0xFF92400E),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (_photos.isEmpty)
            CustomPaint(
              painter: const _DashedRRectPainter(
                color: Color(0xFFCBD5E1),
                radius: AppTheme.cardRadius,
              ),
              child: Container(
                height: 160,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFCBD5E1)),
                      ),
                      child: const Icon(
                        Icons.add_photo_alternate_outlined,
                        size: 26,
                        color: AppColors.emergencyRed,
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'Kolon, çatlak veya dış cephe fotoğrafları ekleyin',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.primaryText,
                      ),
                    ),
                    const SizedBox(height: 3),
                    const Text(
                      'Fotoğraflar otomatik sıkıştırılarak gönderilir (maks. 1280px)',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AppColors.secondaryText,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            Column(
              children: [
                for (int i = 0; i < _photos.length; i++) ...[
                  _buildDraftPhotoCard(i),
                  if (i < _photos.length - 1) const SizedBox(height: 10),
                ],
              ],
            ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _SourceButton(
                  icon: Icons.photo_camera_outlined,
                  iconColor: AppColors.emergencyRed,
                  label: '+ Fotoğraf Çek',
                  onTap: _isAnalyzing ? null : _addPhotoFromCamera,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _SourceButton(
                  icon: Icons.photo_library_outlined,
                  iconColor: const Color(0xFF283044),
                  label: '+ Galeriden Ekle',
                  onTap: _isAnalyzing ? null : _addPhotosFromGallery,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDraftPhotoCard(int index) {
    final photo = _photos[index];
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFCBD5E1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.file(
                  photo.file,
                  width: 68,
                  height: 68,
                  fit: BoxFit.cover,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          'Fotoğraf #${index + 1}',
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primaryText,
                          ),
                        ),
                        const Spacer(),
                        IconButton(
                          onPressed: () => _editPhotoCaption(index),
                          tooltip: 'Açıklama Ekle',
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(
                            Icons.edit_note_rounded,
                            size: 20,
                            color: AppColors.secondaryText,
                          ),
                        ),
                        IconButton(
                          onPressed: () {
                            setState(() {
                              _photos.removeAt(index);
                            });
                          },
                          tooltip: 'Fotoğrafı Sil',
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(
                            Icons.delete_outline_rounded,
                            size: 20,
                            color: AppColors.criticalRed,
                          ),
                        ),
                      ],
                    ),
                    if (photo.caption.trim().isNotEmpty)
                      Text(
                        photo.caption.trim(),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.secondaryText,
                        ),
                      )
                    else
                      const Text(
                        'Açıklama eklemek için kalem simgesine dokunun',
                        style: TextStyle(
                          fontSize: 11,
                          color: AppColors.secondaryText,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: _photoTypes.map((type) {
              final selected = photo.photoType == type;
              return ChoiceChip(
                label: Text(
                  type,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? Colors.white : AppColors.primaryText,
                  ),
                ),
                selected: selected,
                showCheckmark: false,
                selectedColor: AppColors.emergencyRed,
                backgroundColor: AppColors.surface,
                side: BorderSide(
                  color: selected
                      ? AppColors.emergencyRed
                      : const Color(0xFFCBD5E1),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                visualDensity: VisualDensity.compact,
                onSelected: (_) {
                  setState(() {
                    photo.photoType = type;
                  });
                },
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildSurveyStepCard() {
    final unsureCount = _unsureCount;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            '2. Akıllı Yapısal Hasar Anketi',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: AppColors.primaryText,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Her soru için Evet, Hayır veya Emin Değilim seçeneğini işaretleyin.',
            style: TextStyle(
              fontSize: 12,
              color: AppColors.secondaryText,
            ),
          ),
          const SizedBox(height: 12),
          _SmartSurveyQuestionCard(
            icon: Icons.door_front_door_outlined,
            question: 'Kapı veya pencereler sıkışmış mı?',
            description:
                'Normalde açılan kapı veya pencerelerin zorlanması kat kaymasına işaret edebilir.',
            isCritical: false,
            value: _doorJammed,
            onChanged: (val) => setState(() => _doorJammed = val),
          ),
          const SizedBox(height: 10),
          _SmartSurveyQuestionCard(
            icon: Icons.grid_on_outlined,
            question: 'Demir donatı (inşaat demiri) görünüyor mu?',
            description:
                'Beton dökülmesi sonucu kolon/kiriş içindeki demirlerin görünmesi veya bükülmesi.',
            isCritical: true,
            value: _rebarVisible,
            onChanged: (val) => setState(() => _rebarVisible = val),
          ),
          const SizedBox(height: 10),
          _SmartSurveyQuestionCard(
            icon: Icons.crisis_alert_outlined,
            question: 'Duvarda çapraz (X şeklinde) çatlak var mı?',
            description:
                'Köşelerden 45° açıyla uzanan derin çapraz çatlaklar kesme hasarı göstergesidir.',
            isCritical: false,
            value: _xCracks,
            onChanged: (val) => setState(() => _xCracks = val),
          ),
          const SizedBox(height: 10),
          _SmartSurveyQuestionCard(
            icon: Icons.domain_disabled_outlined,
            question: 'Binada gözle görülür eğilme var mı?',
            description:
                'Yapının yana yatması, temelde oturma veya kat ekseninde kayma gözlemlenmesi.',
            isCritical: true,
            value: _buildingTilted,
            onChanged: (val) => setState(() => _buildingTilted = val),
          ),
          if (unsureCount >= 2) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.cautionAmberBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: AppColors.cautionAmber.withValues(alpha: 0.4),
                ),
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    size: 18,
                    color: Color(0xFF92400E),
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '2 veya daha fazla "Emin Değilim" yanıtı güvenlik nedeniyle YEŞİL KOD verilmesini engeller ve en az SARI KOD atar.',
                      style: TextStyle(
                        fontSize: 12,
                        color: Color(0xFF92400E),
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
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
          const Icon(
            Icons.error_outline,
            color: AppColors.criticalRed,
            size: 20,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: AppColors.criticalRed,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomActionBar() {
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
          child: SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton.icon(
              onPressed: _isAnalyzing ? null : _analyze,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.emergencyRed,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: _isAnalyzing
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2.5,
                      ),
                    )
                  : const Icon(Icons.analytics_outlined, size: 22),
              label: Text(
                _isAnalyzing
                    ? '${_photos.length} Fotoğraf Analiz Ediliyor...'
                    : 'Ön Hasar Analizi Yap',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  InputDecoration _inputDecoration({
    required String hintText,
    required IconData prefixIcon,
  }) {
    return InputDecoration(
      hintText: hintText,
      filled: true,
      fillColor: AppColors.background,
      prefixIcon: Icon(
        prefixIcon,
        size: 19,
        color: const Color(0xFF283044),
      ),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 12,
        vertical: 11,
      ),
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
          width: 1.8,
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
          color: AppColors.primaryText.withValues(alpha: 0.06),
          blurRadius: 8,
          offset: const Offset(0, 2),
        ),
      ],
    );
  }
}

class _SourceButton extends StatelessWidget {
  const _SourceButton({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFFF1F5F9),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: Color(0xFFCBD5E1)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 46),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 19, color: iconColor),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primaryText,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SmartSurveyQuestionCard extends StatelessWidget {
  const _SmartSurveyQuestionCard({
    required this.icon,
    required this.question,
    required this.description,
    required this.isCritical,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String question;
  final String description;
  final bool isCritical;
  final SurveyAnswer value;
  final ValueChanged<SurveyAnswer> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isCritical && value == SurveyAnswer.yes
              ? AppColors.criticalRed
              : const Color(0xFFCBD5E1),
          width: isCritical && value == SurveyAnswer.yes ? 1.5 : 1.0,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                icon,
                size: 20,
                color: isCritical
                    ? AppColors.criticalRed
                    : const Color(0xFF283044),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            question,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.primaryText,
                            ),
                          ),
                        ),
                        if (isCritical) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.criticalRed,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text(
                              'KRİTİK',
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                                letterSpacing: 0.3,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      description,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppColors.secondaryText,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _AnswerOptionButton(
                label: 'Evet',
                isSelected: value == SurveyAnswer.yes,
                selectedColor: isCritical
                    ? AppColors.criticalRed
                    : AppColors.cautionAmber,
                onTap: () => onChanged(SurveyAnswer.yes),
              ),
              const SizedBox(width: 6),
              _AnswerOptionButton(
                label: 'Hayır',
                isSelected: value == SurveyAnswer.no,
                selectedColor: AppColors.safeGreen,
                onTap: () => onChanged(SurveyAnswer.no),
              ),
              const SizedBox(width: 6),
              _AnswerOptionButton(
                label: 'Emin Değilim',
                isSelected: value == SurveyAnswer.unsure,
                selectedColor: const Color(0xFF475569),
                onTap: () => onChanged(SurveyAnswer.unsure),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AnswerOptionButton extends StatelessWidget {
  const _AnswerOptionButton({
    required this.label,
    required this.isSelected,
    required this.selectedColor,
    required this.onTap,
  });

  final String label;
  final bool isSelected;
  final Color selectedColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Material(
        color: isSelected ? selectedColor : AppColors.surface,
        borderRadius: BorderRadius.circular(9),
        child: InkWell(
          borderRadius: BorderRadius.circular(9),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 36),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(9),
              border: Border.all(
                color: isSelected ? selectedColor : const Color(0xFFCBD5E1),
              ),
            ),
            child: Center(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: isSelected ? Colors.white : AppColors.primaryText,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DashedRRectPainter extends CustomPainter {
  const _DashedRRectPainter({
    required this.color,
    required this.radius,
  });

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.6
      ..style = PaintingStyle.stroke;

    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Offset.zero & size,
          Radius.circular(radius),
        ),
      );

    for (final metric in path.computeMetrics()) {
      double distance = 0;
      const dashLength = 7.0;
      const gapLength = 5.0;
      while (distance < metric.length) {
        final next = (distance + dashLength).clamp(0.0, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance += dashLength + gapLength;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedRRectPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.radius != radius;
}

class _InlinePhotoTip extends StatelessWidget {
  const _InlinePhotoTip({
    required this.dotColor,
    required this.label,
    required this.text,
  });

  final Color dotColor;
  final String label;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
          ),
        ),
        const SizedBox(width: 7),
        Expanded(
          child: RichText(
            text: TextSpan(
              style: const TextStyle(
                fontSize: 11.5,
                color: AppColors.primaryText,
                height: 1.3,
              ),
              children: [
                TextSpan(
                  text: '$label ',
                  style: TextStyle(fontWeight: FontWeight.w700, color: dotColor),
                ),
                TextSpan(text: text),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
