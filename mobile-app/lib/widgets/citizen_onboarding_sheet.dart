import 'package:material_ui/material_ui.dart';

import '../services/local_storage_service.dart';
import '../theme/app_theme.dart';

/// Vatandaşlar için 4 adımlı kapsamlı "Nasıl Çalışır?" rehber penceresi.
Future<void> showCitizenOnboardingSheet(BuildContext context) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const _CitizenOnboardingSheet(),
  );
}

class _CitizenOnboardingSheet extends StatefulWidget {
  const _CitizenOnboardingSheet();

  @override
  State<_CitizenOnboardingSheet> createState() =>
      _CitizenOnboardingSheetState();
}

class _CitizenOnboardingSheetState extends State<_CitizenOnboardingSheet> {
  final _pageController = PageController();
  final _storage = LocalStorageService();
  int _currentPage = 0;

  static const int _totalPages = 4;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    await _storage.setHideCitizenOnboarding(true);
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  void _next() {
    if (_currentPage < _totalPages - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOut,
      );
    } else {
      _finish();
    }
  }

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.of(context).size.height * 0.82;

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
                color: AppColors.cardBorder,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Nasıl Çalışır?',
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primaryText,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _finish,
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.secondaryText,
                    ),
                    child: const Text(
                      'Atla',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            SizedBox(
              height: 310,
              child: PageView(
                controller: _pageController,
                onPageChanged: (idx) => setState(() => _currentPage = idx),
                children: const [
                  _SlideWorkflow(),
                  _SlideColors(),
                  _SlideSurvey(),
                  _SlidePhotography(),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 16),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(
                      _totalPages,
                      (index) => AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        width: _currentPage == index ? 22 : 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: _currentPage == index
                              ? AppColors.primarySlate
                              : AppColors.cardBorder,
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton(
                      onPressed: _next,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primarySlate,
                        foregroundColor: Colors.white,
                      ),
                      child: Text(
                        _currentPage == _totalPages - 1 ? 'Başla' : 'İleri',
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

class _SlideWorkflow extends StatelessWidget {
  const _SlideWorkflow();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _SlideHeader(
            icon: Icons.account_tree_outlined,
            title: '4 Adımda Hızlı Hasar Triyajı',
            subtitle: 'Her bildirim mühendis onayından geçer.',
          ),
          const SizedBox(height: 16),
          const _StepRow(
            number: '1',
            text: 'Bina fotoğrafları ve 4 kısa soruyu doldurun.',
          ),
          const SizedBox(height: 10),
          const _StepRow(
            number: '2',
            text: 'Yapay zekâ (YOLOv8) ön risk kodunu hesaplar.',
          ),
          const SizedBox(height: 10),
          const _StepRow(
            number: '3',
            text: 'İnşaat mühendisi dosyayı inceler ve onaylar.',
          ),
          const SizedBox(height: 10),
          const _StepRow(
            number: '4',
            text: 'Onaylı bina AFAD öncelik haritasına eklenir.',
          ),
        ],
      ),
    );
  }
}

class _SlideColors extends StatelessWidget {
  const _SlideColors();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SlideHeader(
            icon: Icons.palette_outlined,
            title: 'Triyaj Renklerinin Anlamı',
            subtitle: 'Öncelik ve güvenlik seviyesi kodları',
          ),
          SizedBox(height: 14),
          _ColorInfoRow(
            color: AppColors.criticalRed,
            bg: AppColors.criticalRedBg,
            label: 'KIRMIZI',
            description: 'Kritik risk! Binaya girmeyin, 112\'yi arayın.',
          ),
          SizedBox(height: 10),
          _ColorInfoRow(
            color: AppColors.cautionAmber,
            bg: AppColors.cautionAmberBg,
            label: 'SARI',
            description: 'Orta risk. Mühendis incelemesini bekleyin.',
          ),
          SizedBox(height: 10),
          _ColorInfoRow(
            color: AppColors.safeGreen,
            bg: AppColors.safeGreenBg,
            label: 'YEŞİL',
            description: 'Belirgin yapısal hasar görülmedi (ön değerlendirme).',
          ),
        ],
      ),
    );
  }
}

class _SlideSurvey extends StatelessWidget {
  const _SlideSurvey();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _SlideHeader(
            icon: Icons.quiz_outlined,
            title: 'Akıllı Anket & Emin Değilim',
            subtitle: 'Güvenliğiniz için tedbirli karar motoru',
          ),
          const SizedBox(height: 16),
          _BulletCard(
            bg: AppColors.criticalRedBg,
            accent: AppColors.criticalRed,
            text:
                'KRİTİK sorularda "Evet" yanıtı (donatı görünür / bina eğik) sonucu doğrudan KIRMIZI yapar.',
          ),
          const SizedBox(height: 10),
          _BulletCard(
            bg: AppColors.cautionAmberBg,
            accent: AppColors.cautionAmber,
            text:
                '2 veya daha fazla "Emin Değilim" seçilirse güvenlik için YEŞİL verilmez (en az SARI).',
          ),
          const SizedBox(height: 10),
          _BulletCard(
            bg: const Color(0xFFF1F5F9),
            accent: AppColors.primarySlate,
            text:
                'Tahmin etmek yerine emin olmadığınızda "Emin Değilim" seçmek daha güvenlidir.',
          ),
        ],
      ),
    );
  }
}

class _SlidePhotography extends StatelessWidget {
  const _SlidePhotography();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _SlideHeader(
            icon: Icons.photo_camera_outlined,
            title: 'Doğru Fotoğraf Nasıl Çekilir?',
            subtitle: 'Net kareler daha doğru analiz sağlar.',
          ),
          const SizedBox(height: 16),
          _BulletCard(
            bg: const Color(0xFFF0FDF4),
            accent: Color(0xFF15803D),
            text:
                'Çekin: Taşıyıcı kolon, kiriş, X çatlak, görünür demir ve dış cephe.',
          ),
          const SizedBox(height: 10),
          _BulletCard(
            bg: const Color(0xFFFEF2F2),
            accent: AppColors.criticalRed,
            text:
                'Kaçının: Yüzeysel boya/sıva çatlağı, eşya dağınıklığı ve bulanık/karanlık kare.',
          ),
          const SizedBox(height: 10),
          _BulletCard(
            bg: const Color(0xFFEFF6FF),
            accent: Color(0xFF1D4ED8),
            text:
                'Teknik: 1.5–2 m genel kare + yakın çekim ekleyin, dik tutun ve flaş kullanın.',
          ),
        ],
      ),
    );
  }
}

class _SlideHeader extends StatelessWidget {
  const _SlideHeader({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: AppColors.primarySlate.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: AppColors.primarySlate, size: 22),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primaryText,
                ),
              ),
              Text(
                subtitle,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.secondaryText,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow({required this.number, required this.text});

  final String number;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 26,
          height: 26,
          decoration: const BoxDecoration(
            color: AppColors.primarySlate,
            shape: BoxShape.circle,
          ),
          child: Center(
            child: Text(
              number,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              fontSize: 13.5,
              color: AppColors.primaryText,
              height: 1.35,
            ),
          ),
        ),
      ],
    );
  }
}

class _ColorInfoRow extends StatelessWidget {
  const _ColorInfoRow({
    required this.color,
    required this.bg,
    required this.label,
    required this.description,
  });

  final Color color;
  final Color bg;
  final String label;
  final String description;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: RichText(
              text: TextSpan(
                style: const TextStyle(
                  fontSize: 12.5,
                  color: AppColors.primaryText,
                ),
                children: [
                  TextSpan(
                    text: '$label: ',
                    style: TextStyle(fontWeight: FontWeight.w800, color: color),
                  ),
                  TextSpan(text: description),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BulletCard extends StatelessWidget {
  const _BulletCard({
    required this.bg,
    required this.accent,
    required this.text,
  });

  final Color bg;
  final Color accent;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accent.withValues(alpha: 0.25)),
      ),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 12.5,
          color: AppColors.primaryText,
          height: 1.4,
        ),
      ),
    );
  }
}
