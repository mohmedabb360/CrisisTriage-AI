import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../models/triage_result.dart';
import '../services/api_service.dart';
import '../services/local_storage_service.dart';
import '../theme/app_theme.dart';
import 'assessment_screen.dart';
import 'history_profile_screen.dart';
import 'result_screen.dart';

/// CrisisTriage-AI ana kabuk ekranı (Ana Sayfa + Alt Gezinme Çubuğu).
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.session,
    required this.onLogout,
  });

  final UserSession session;
  final VoidCallback onLogout;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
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

  int _currentIndex = 0;
  List<TriageResult> _history = [];
  bool _isLoadingHistory = true;

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    final localItems = await _storageService.getInspectionHistory();
    if (!mounted) return;
    setState(() {
      _history = localItems;
      _isLoadingHistory = false;
    });

    final token = widget.session.accessToken;
    if (token == null || token.isEmpty) return;

    try {
      final remoteItems = await _apiService.fetchReports(token);
      final localById = {for (final item in localItems) item.id: item};

      // Sunucu kayıtlarını yerel fotoğraf yollarıyla birleştir.
      final merged = <TriageResult>[];
      final seenIds = <String>{};

      for (final remote in remoteItems) {
        final localMatch = localById[remote.id];
        merged.add(
          remote.copyWith(imagePath: localMatch?.imagePath),
        );
        seenIds.add(remote.id);
      }

      for (final local in localItems) {
        if (!seenIds.contains(local.id)) {
          merged.add(local);
        }
      }

      merged.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      await _storageService.replaceInspectionHistory(merged);

      if (!mounted) return;
      setState(() {
        _history = merged;
      });
    } catch (_) {
      // Sunucuya erişilemezse yerel önbellek gösterilmeye devam eder.
    }
  }

  void _selectTab(int index) {
    setState(() {
      _currentIndex = index;
    });
  }

  Future<void> _handleAnalysisCompleted(TriageResult result) async {
    await _loadHistory();
  }

  Future<void> _handleDeleteReport(String reportId) async {
    await _storageService.deleteInspectionResult(reportId);
    final token = widget.session.accessToken;
    if (token != null && token.isNotEmpty) {
      try {
        await _apiService.deleteReport(reportId, token);
      } catch (_) {
        // Çevrimdışıysa yerel silme yeterlidir.
      }
    }
    await _loadHistory();
  }

  String _formatTurkishDate(DateTime date) {
    final month = _turkishMonths[date.month - 1];
    final hour = date.hour.toString().padLeft(2, '0');
    final minute = date.minute.toString().padLeft(2, '0');
    return '${date.day} $month ${date.year}, $hour:$minute';
  }

  IconData _roleIcon(String role) {
    switch (role) {
      case 'İnşaat Mühendisi':
        return Icons.engineering;
      case 'Arama Kurtarma':
        return Icons.health_and_safety_outlined;
      default:
        return Icons.person_outline;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: IndexedStack(
        index: _currentIndex,
        children: [
          _buildDashboardTab(),
          AssessmentScreen(
            onBackToHome: () => _selectTab(0),
            onAnalysisCompleted: _handleAnalysisCompleted,
            accessToken: widget.session.accessToken,
          ),
          HistoryProfileScreen(
            session: widget.session,
            history: _history,
            onRefresh: _loadHistory,
            onDeleteReport: _handleDeleteReport,
            onLogout: widget.onLogout,
          ),
        ],
      ),
      bottomNavigationBar: _buildBottomNav(),
    );
  }

  Widget _buildBottomNav() {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(
          top: BorderSide(color: Color(0xFFCBD5E1)),
        ),
      ),
      child: BottomNavigationBar(
        currentIndex: _currentIndex,
        onTap: _selectTab,
        type: BottomNavigationBarType.fixed,
        backgroundColor: AppColors.surface,
        elevation: 0,
        selectedItemColor: AppColors.emergencyRed,
        unselectedItemColor: const Color(0xFF283044),
        selectedFontSize: 12,
        unselectedFontSize: 12,
        selectedLabelStyle: const TextStyle(fontWeight: FontWeight.w600),
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.home_outlined),
            activeIcon: Icon(Icons.home),
            label: 'Ana Sayfa',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.add_a_photo_outlined),
            activeIcon: Icon(Icons.add_a_photo),
            label: 'Yeni Analiz',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.history_outlined),
            activeIcon: Icon(Icons.history),
            label: 'Geçmiş & Profil',
          ),
        ],
      ),
    );
  }

  Widget _buildDashboardTab() {
    final totalCount = _history.length;
    final redCount = _history.where((item) => item.isRed).length;
    final greenCount = _history.where((item) => item.isGreen).length;
    final recentItems = _history.take(5).toList();

    return SafeArea(
      child: RefreshIndicator(
        color: AppColors.emergencyRed,
        onRefresh: _loadHistory,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildGreetingHeader(),
                  const SizedBox(height: 20),
                  _buildHeroActionCard(),
                  const SizedBox(height: 20),
                  _buildQuickStatsRow(
                    totalCount: totalCount,
                    redCount: redCount,
                    greenCount: greenCount,
                  ),
                  const SizedBox(height: 20),
                  _buildRecentHeader(),
                  const SizedBox(height: 8),
                  if (_isLoadingHistory)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 32),
                      child: Center(
                        child: CircularProgressIndicator(
                          color: AppColors.emergencyRed,
                        ),
                      ),
                    )
                  else if (recentItems.isEmpty)
                    _buildEmptyHistoryCard()
                  else
                    Column(
                      children: [
                        for (int i = 0; i < recentItems.length; i++) ...[
                          _buildRecentInspectionCard(recentItems[i]),
                          if (i < recentItems.length - 1)
                            const SizedBox(height: 8),
                        ],
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildGreetingHeader() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Merhaba, ${widget.session.fullName}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primaryText,
                  letterSpacing: -0.2,
                ),
              ),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: const Color(0xFFCBD5E1)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _roleIcon(widget.session.role),
                      size: 15,
                      color: AppColors.emergencyRed,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      widget.session.role,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF283044),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Material(
          color: AppColors.surface,
          shape: const CircleBorder(
            side: BorderSide(color: Color(0xFFCBD5E1)),
          ),
          elevation: 0,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Yeni bildiriminiz bulunmuyor.'),
                ),
              );
            },
            child: SizedBox(
              width: 48,
              height: 48,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  const Icon(
                    Icons.notifications_outlined,
                    size: 22,
                    color: AppColors.primaryText,
                  ),
                  Positioned(
                    top: 11,
                    right: 12,
                    child: Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: AppColors.emergencyRed,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: AppColors.surface,
                          width: 2,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHeroActionCard() {
    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.emergencyRed,
            Color(0xFF93000B),
          ],
        ),
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        boxShadow: [
          BoxShadow(
            color: AppColors.emergencyRed.withValues(alpha: 0.28),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppTheme.cardRadius),
          onTap: () => _selectTab(1),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'YOLOv8 + Saha Anketi',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFFFFEDEA),
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Yeni Hasar Analizi Başlat',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                          height: 1.25,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Kolon veya duvar fotoğrafı ile hızlı triyaj',
                        style: TextStyle(
                          fontSize: 12,
                          color: Color(0xFFFFEDEA),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.25),
                    ),
                  ),
                  child: const Icon(
                    Icons.document_scanner_outlined,
                    size: 30,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildQuickStatsRow({
    required int totalCount,
    required int redCount,
    required int greenCount,
  }) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: _StatCard(
              label: 'Toplam Analiz',
              value: '$totalCount',
              valueColor: AppColors.primaryText,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _StatCard(
              label: 'Kırmızı Kod',
              value: '$redCount',
              valueColor: AppColors.criticalRed,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _StatCard(
              label: 'Yeşil Kod',
              value: '$greenCount',
              valueColor: const Color(0xFF006E2D),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRecentHeader() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        const Text(
          'Son Analizler',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: AppColors.primaryText,
          ),
        ),
        TextButton(
          onPressed: () => _selectTab(2),
          style: TextButton.styleFrom(
            foregroundColor: AppColors.emergencyRed,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          ),
          child: const Text(
            'Tümünü Gör',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyHistoryCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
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
      ),
      child: Column(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(
              Icons.fact_check_outlined,
              size: 28,
              color: Color(0xFF283044),
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'Henüz kayıtlı analiz yok',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AppColors.primaryText,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Yeni bir hasar analizi başlattığınızda sonuçlar burada listelenir.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              color: AppColors.secondaryText,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: () => _selectTab(1),
            icon: const Icon(Icons.add_a_photo_outlined, size: 18),
            label: const Text('İlk Analizi Başlat'),
          ),
        ],
      ),
    );
  }

  Widget _buildRecentInspectionCard(TriageResult item) {
    final title = (item.buildingLabel != null &&
            item.buildingLabel!.trim().isNotEmpty)
        ? item.buildingLabel!.trim()
        : 'Yapısal Hasar Analizi';
    final filePath = item.imagePath;
    final hasFile = filePath != null &&
        filePath.isNotEmpty &&
        File(filePath).existsSync();

    return Container(
      decoration: BoxDecoration(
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
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppTheme.cardRadius),
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => ResultScreen(
                  result: item,
                  isAlreadySaved: true,
                ),
              ),
            );
          },
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    width: 64,
                    height: 64,
                    color: const Color(0xFFF1F5F9),
                    child: hasFile
                        ? Image.file(
                            File(filePath),
                            fit: BoxFit.cover,
                          )
                        : const Icon(
                            Icons.apartment_rounded,
                            size: 28,
                            color: AppColors.secondaryText,
                          ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: AppColors.primaryText,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _formatTurkishDate(item.createdAt),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: Color(0xFF283044),
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                _TriagePill(code: item.triageCode),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.label,
    required this.value,
    required this.valueColor,
  });

  final String label;
  final String value;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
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
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: Color(0xFF283044),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: valueColor,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _TriagePill extends StatelessWidget {
  const _TriagePill({required this.code});

  final String code;

  @override
  Widget build(BuildContext context) {
    final normalized = code.trim().toUpperCase();
    late final Color bg;
    late final Color fg;
    late final String label;
    late final IconData icon;

    switch (normalized) {
      case 'RED':
        bg = const Color(0xFFFFEDEA);
        fg = const Color(0xFF690005);
        label = 'KIRMIZI';
        icon = Icons.dangerous;
      case 'YELLOW':
        bg = const Color(0xFFFFEDE3);
        fg = const Color(0xFF6E3900);
        label = 'SARI';
        icon = Icons.warning_amber_rounded;
      case 'GREEN':
        bg = const Color(0xFFC5FFC8);
        fg = const Color(0xFF003914);
        label = 'YEŞİL';
        icon = Icons.check_circle;
      default:
        bg = AppColors.border;
        fg = AppColors.primaryText;
        label = normalized.isEmpty ? 'BELİRSİZ' : normalized;
        icon = Icons.help_outline;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: fg),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}
