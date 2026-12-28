import 'package:material_ui/material_ui.dart';

import '../services/local_storage_service.dart';
import '../theme/app_theme.dart';

/// 3 bölümlü görsel Fotoğraf Çekim Rehberi alt penceresini açar.
Future<void> showPhotoGuideSheet(
  BuildContext context, {
  bool showDontShowAgain = true,
}) async {
  final storage = LocalStorageService();
  final shouldShow = await storage.shouldShowPhotoGuide();
  if (!context.mounted) return;

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) => _PhotoGuideSheetContent(
      initialDontShowAgain: !shouldShow,
      showDontShowAgain: showDontShowAgain,
      storage: storage,
    ),
  );
}

class _PhotoGuideSheetContent extends StatefulWidget {
  const _PhotoGuideSheetContent({
    required this.initialDontShowAgain,
    required this.showDontShowAgain,
    required this.storage,
  });

  final bool initialDontShowAgain;
  final bool showDontShowAgain;
  final LocalStorageService storage;

  @override
  State<_PhotoGuideSheetContent> createState() =>
      _PhotoGuideSheetContentState();
}

class _PhotoGuideSheetContentState extends State<_PhotoGuideSheetContent> {
  late bool _dontShowAgain = widget.initialDontShowAgain;

  Future<void> _closeAndSave() async {
    if (widget.showDontShowAgain) {
      await widget.storage.setHidePhotoGuide(_dontShowAgain);
    }
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.of(context).size.height * 0.88;

    return Container(
      constraints: BoxConstraints(maxHeight: maxHeight),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 42,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0xFFCBD5E1),
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 12, 10),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: AppColors.emergencyRed.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.camera_enhance_outlined,
                      color: AppColors.emergencyRed,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Fotoğraf Çekim Rehberi',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primaryText,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Doğru yapay zekâ analizi için çekim kuralları',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: AppColors.secondaryText,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: _closeAndSave,
                    tooltip: 'Kapat',
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: const [
                    _GuideSectionCard(
                      icon: Icons.check_circle_outline_rounded,
                      title: 'Önemli — Mutlaka Çekin',
                      accentColor: Color(0xFF15803D),
                      bgColor: Color(0xFFF0FDF4),
                      borderColor: Color(0xFFBBF7D0),
                      bullets: [
                        'Taşıyıcı kolonlar (özellikle zemin kat ve bodrum kolonları)',
                        'Kirişler ve kolon–kiriş birleşim bölgeleri',
                        'Duvarlarda çapraz (X şeklinde) kesme çatlakları',
                        'Açığa çıkmış veya burkulmuş inşaat demiri (donatı)',
                        'Binanın dış cephesi ve gözle görülür eğilme / oturma',
                      ],
                    ),
                    SizedBox(height: 12),
                    _GuideSectionCard(
                      icon: Icons.cancel_outlined,
                      title: 'Önemsiz / Yanıltıcı — Kaçının',
                      accentColor: Color(0xFFB91C1C),
                      bgColor: Color(0xFFFEF2F2),
                      borderColor: Color(0xFFFECACA),
                      bullets: [
                        'Yüzeysel boya veya sıva çatlakları (taşıyıcı olmayan)',
                        'Devrilmiş eşyalar, mobilya ve dağınıklık görüntüleri',
                        'Karanlık, bulanık veya titrek fotoğraflar',
                        'Çok uzaktan çekilmiş belirsiz genel açılar',
                      ],
                    ),
                    SizedBox(height: 12),
                    _GuideSectionCard(
                      icon: Icons.photo_camera_outlined,
                      title: 'Doğru Çekim Teknikleri',
                      accentColor: Color(0xFF1D4ED8),
                      bgColor: Color(0xFFEFF6FF),
                      borderColor: Color(0xFFBFDBFE),
                      bullets: [
                        'Yapı elemanının tamamı görünecek şekilde 1.5–2 metre mesafeden genel kare çekin',
                        'Hasarlı bölge için ayrıca net bir yakın çekim ekleyin',
                        'Kamerayı eğmeden dik ve düz tutun',
                        'Yetersiz ışıkta mutlaka flaş kullanın',
                      ],
                    ),
                  ],
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
              decoration: const BoxDecoration(
                color: AppColors.surface,
                border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.showDontShowAgain)
                    CheckboxListTile(
                      value: _dontShowAgain,
                      onChanged: (value) {
                        setState(() {
                          _dontShowAgain = value ?? false;
                        });
                      },
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      activeColor: AppColors.emergencyRed,
                      title: const Text(
                        'Bir daha otomatik gösterme',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: AppColors.primaryText,
                        ),
                      ),
                    ),
                  const SizedBox(height: 4),
                  SizedBox(
                    height: 48,
                    child: ElevatedButton.icon(
                      onPressed: _closeAndSave,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.emergencyRed,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: const Icon(Icons.check_rounded, size: 20),
                      label: const Text(
                        'Anladım, Devam Et',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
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
}

class _GuideSectionCard extends StatelessWidget {
  const _GuideSectionCard({
    required this.icon,
    required this.title,
    required this.accentColor,
    required this.bgColor,
    required this.borderColor,
    required this.bullets,
  });

  final IconData icon;
  final String title;
  final Color accentColor;
  final Color bgColor;
  final Color borderColor;
  final List<String> bullets;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 20, color: accentColor),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: accentColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (final item in bullets)
            Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Container(
                      width: 5,
                      height: 5,
                      decoration: BoxDecoration(
                        color: accentColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      item,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.primaryText,
                        height: 1.4,
                      ),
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
