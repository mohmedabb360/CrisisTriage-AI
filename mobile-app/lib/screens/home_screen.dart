import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/triage_result.dart';
import '../services/api_service.dart';
import '../services/local_storage_service.dart';
import '../services/offline_queue_service.dart';
import '../theme/app_theme.dart';
import '../widgets/citizen_onboarding_sheet.dart';
import '../widgets/report_badges.dart';
import '../widgets/report_thumbnail.dart';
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
  final _offlineQueue = OfflineQueueService();
  StreamSubscription<bool>? _connectivitySub;

  int _currentIndex = 0;
  int _pendingSyncCount = 0;
  bool _isSyncingQueue = false;
  List<TriageResult> _history = [];
  bool _isLoadingHistory = true;

  @override
  void initState() {
    super.initState();
    _loadHistory();
    _refreshPendingCount();
    _connectivitySub = _offlineQueue.onConnectivityChanged.listen((online) {
      if (online) {
        _syncOfflineQueue(silentIfEmpty: true);
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _maybeShowCitizenOnboarding();
    });
  }

  Future<void> _maybeShowCitizenOnboarding() async {
    final show = await _storageService.shouldShowCitizenOnboarding();
    if (!mounted || !show) return;
    await showCitizenOnboardingSheet(context);
  }

  @override
  void dispose() {
    _connectivitySub?.cancel();
    super.dispose();
  }

  Future<void> _refreshPendingCount() async {
    final count = await _offlineQueue.getPendingCount();
    if (!mounted) return;
    setState(() {
      _pendingSyncCount = count;
    });
  }

  Future<void> _syncOfflineQueue({bool silentIfEmpty = false}) async {
    final token = widget.session.accessToken;
    if (_isSyncingQueue || token == null || token.isEmpty) {
      await _refreshPendingCount();
      return;
    }
    setState(() => _isSyncingQueue = true);
    final synced = await _offlineQueue.syncPendingReports(token);
    final remaining = await _offlineQueue.getPendingCount();
    if (!mounted) return;
    setState(() {
      _isSyncingQueue = false;
      _pendingSyncCount = remaining;
    });
    if (synced > 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('$synced adet bekleyen rapor sunucuya gönderildi.'),
        ),
      );
      await _loadHistory();
    } else if (!silentIfEmpty && remaining > 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Sunucuya ulaşılamadı. Raporlar kuyrukta bekliyor.'),
        ),
      );
    }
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
    await _refreshPendingCount();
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

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (_currentIndex != 0) {
          _selectTab(0);
          return;
        }
        final shouldExit = await showExitConfirmDialog(context);
        if (shouldExit) {
          await SystemNavigator.pop();
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: IndexedStack(
          index: _currentIndex,
          children: [
            _buildDashboardTab(),
            AssessmentScreen(
              onBackToHome: () => _selectTab(0),
              onAnalysisCompleted: _handleAnalysisCompleted,
              accessToken: widget.session.accessToken,
              citizenName: widget.session.fullName,
              citizenPhone: widget.session.phone,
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
      ),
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
        selectedItemColor: AppColors.primarySlate,
        unselectedItemColor: AppColors.secondaryText,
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
            label: 'Taleplerim & Profil',
          ),
        ],
      ),
    );
  }

  Widget _buildDashboardTab() {
    final totalCount = _history.length;
    final redCount = _history.where((item) => item.isRed).length;
    final yellowCount = _history.where((item) => item.isYellow).length;
    final greenCount = _history.where((item) => item.isGreen).length;
    final recentItems = _history.take(5).toList();

    return SafeArea(
      child: RefreshIndicator(
        color: AppColors.primarySlate,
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
                  if (_pendingSyncCount > 0) ...[
                    const SizedBox(height: 12),
                    _buildOfflineQueueBanner(),
                  ],
                  const SizedBox(height: 18),
                  _buildHeroActionCard(),
                  const SizedBox(height: 12),
                  _buildEmergencyQuickStrip(),
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: () => showCitizenOnboardingSheet(context),
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.primarySlate,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        minimumSize: const Size(0, 34),
                      ),
                      icon: const Icon(Icons.menu_book_outlined, size: 17),
                      label: const Text(
                        'Nasıl Çalışır?',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  _buildQuickStatsGrid(
                    totalCount: totalCount,
                    redCount: redCount,
                    yellowCount: yellowCount,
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
              RoleBadge(
                role: widget.session.role,
                imoSicilNo: widget.session.imoSicilNo,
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
            AppColors.primarySlate,
            Color(0xFF0F172A),
          ],
        ),
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        boxShadow: [
          BoxShadow(
            color: AppColors.primarySlate.withValues(alpha: 0.24),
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

  Widget _buildOfflineQueueBanner() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.cautionAmberBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: AppColors.cautionAmber.withValues(alpha: 0.45),
        ),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.cloud_upload_outlined,
            color: Color(0xFF92400E),
            size: 20,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '$_pendingSyncCount rapor çevrimdışı kuyrukta bekliyor.',
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: Color(0xFF92400E),
              ),
            ),
          ),
          TextButton(
            onPressed: _isSyncingQueue
                ? null
                : () => _syncOfflineQueue(silentIfEmpty: false),
            style: TextButton.styleFrom(
              foregroundColor: const Color(0xFF92400E),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              minimumSize: const Size(0, 32),
            ),
            child: Text(
              _isSyncingQueue ? 'Gönderiliyor...' : 'Şimdi Eşitle',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmergencyQuickStrip() {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.criticalRedBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppColors.criticalRed.withValues(alpha: 0.35),
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => showEmergencyDialog(context),
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Icon(
                  Icons.emergency_rounded,
                  color: AppColors.criticalRed,
                  size: 24,
                ),
                SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '112 / AFAD Acil Yardım',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF7F1D1D),
                        ),
                      ),
                      Text(
                        'Acil durum güvenliği ve hızlı erişim',
                        style: TextStyle(
                          fontSize: 12,
                          color: Color(0xFF991B1B),
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  color: AppColors.criticalRed,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildQuickStatsGrid({
    required int totalCount,
    required int redCount,
    required int yellowCount,
    required int greenCount,
  }) {
    return Column(
      children: [
        Row(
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
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _StatCard(
                label: 'Sarı Kod',
                value: '$yellowCount',
                valueColor: AppColors.cautionAmber,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _StatCard(
                label: 'Yeşil Kod',
                value: '$greenCount',
                valueColor: AppColors.safeGreen,
              ),
            ),
          ],
        ),
      ],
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
            foregroundColor: AppColors.primarySlate,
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
              color: AppColors.secondaryText,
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
    final title = item.displayTitle;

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
                ReportThumbnail(report: item, size: 62, radius: 12),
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
                      const SizedBox(height: 3),
                      Text(
                        _formatTurkishDate(item.createdAt),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: AppColors.secondaryText,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                      if (item.hasLocation) ...[
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            const Icon(
                              Icons.location_on_outlined,
                              size: 13,
                              color: AppColors.secondaryText,
                            ),
                            const SizedBox(width: 3),
                            Expanded(
                              child: Text(
                                '${item.latitude!.toStringAsFixed(4)}, ${item.longitude!.toStringAsFixed(4)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: AppColors.secondaryText,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          TriageCodePill(
                            code: item.effectiveTriageCode,
                            compact: true,
                          ),
                          WorkflowStatusPill(
                            status: item.workflowStatus,
                            compact: true,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                const Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: AppColors.secondaryText,
                ),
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
              color: AppColors.secondaryText,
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
