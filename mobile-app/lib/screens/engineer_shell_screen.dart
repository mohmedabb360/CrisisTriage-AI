import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/triage_result.dart';
import '../services/api_service.dart';
import '../services/local_storage_service.dart';
import '../theme/app_theme.dart';
import '../widgets/notifications_sheet.dart';
import '../widgets/report_badges.dart';
import '../widgets/report_thumbnail.dart';
import '../widgets/server_settings_dialog.dart';
import 'engineer_review_screen.dart';

/// İnşaat Mühendisi rolüne özel ana kabuk ekranı.
/// "Yeni Analiz" sekmesi kesinlikle yer almaz.
class EngineerShellScreen extends StatefulWidget {
  const EngineerShellScreen({
    super.key,
    required this.session,
    required this.onLogout,
  });

  final UserSession session;
  final VoidCallback onLogout;

  @override
  State<EngineerShellScreen> createState() => _EngineerShellScreenState();
}

class _EngineerShellScreenState extends State<EngineerShellScreen> {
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
  String _pendingFilter = 'ALL';
  List<TriageResult> _reports = [];
  bool _isLoading = true;
  bool _isOnlineSync = false;

  @override
  void initState() {
    super.initState();
    _loadReports();
  }

  int _severityRank(TriageResult item) {
    switch (item.effectiveTriageCode) {
      case 'RED':
        return 0;
      case 'YELLOW':
        return 1;
      case 'GREEN':
        return 2;
      default:
        return 3;
    }
  }

  List<TriageResult> _sortByPriority(List<TriageResult> items) {
    final copy = [...items];
    copy.sort((a, b) {
      final sev = _severityRank(a).compareTo(_severityRank(b));
      if (sev != 0) return sev;
      return b.createdAt.compareTo(a.createdAt);
    });
    return copy;
  }

  Future<void> _loadReports() async {
    final localItems = await _storageService.getInspectionHistory();
    if (!mounted) return;
    setState(() {
      _reports = _sortByPriority(localItems);
      _isLoading = false;
    });

    final token = widget.session.accessToken;
    if (token == null || token.isEmpty) {
      setState(() => _isOnlineSync = false);
      return;
    }

    try {
      final remoteItems = await _apiService.fetchReports(token);
      final localById = {for (final item in localItems) item.id: item};
      final merged = remoteItems
          .map(
            (remote) => remote.copyWith(
              imagePath: localById[remote.id]?.imagePath ?? remote.imagePath,
            ),
          )
          .toList();
      final sorted = _sortByPriority(merged);
      await _storageService.replaceInspectionHistory(sorted);
      if (!mounted) return;
      setState(() {
        _reports = sorted;
        _isOnlineSync = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _isOnlineSync = false);
    }
  }

  String _formatDate(DateTime date) {
    final month = _turkishMonths[date.month - 1];
    final hour = date.hour.toString().padLeft(2, '0');
    final minute = date.minute.toString().padLeft(2, '0');
    return '${date.day} $month ${date.year}, $hour:$minute';
  }

  Future<void> _confirmLogout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Çıkış Yap'),
        content: const Text(
          'Oturumunuzu kapatmak istediğinize emin misiniz?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('İptal'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: TextButton.styleFrom(
              foregroundColor: AppColors.primarySlate,
            ),
            child: const Text('Çıkış Yap'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      widget.onLogout();
    }
  }

  @override
  Widget build(BuildContext context) {
    final pendingReports =
        _sortByPriority(_reports.where((r) => r.isPendingReview).toList());
    final confirmedReports =
        _sortByPriority(_reports.where((r) => !r.isPendingReview).toList());

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (_currentIndex != 0) {
          setState(() => _currentIndex = 0);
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
            _buildPendingTab(pendingReports, confirmedReports.length),
            _buildConfirmedTab(confirmedReports),
            _buildProfileTab(pendingReports.length, confirmedReports.length),
          ],
        ),
        bottomNavigationBar: Container(
          decoration: const BoxDecoration(
            color: AppColors.surface,
            border: Border(top: BorderSide(color: Color(0xFFCBD5E1))),
          ),
          child: BottomNavigationBar(
            currentIndex: _currentIndex,
            onTap: (idx) => setState(() => _currentIndex = idx),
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
                icon: Icon(Icons.assignment_late_outlined),
                activeIcon: Icon(Icons.assignment_late),
                label: 'Mühendis Paneli',
              ),
              BottomNavigationBarItem(
                icon: Icon(Icons.verified_outlined),
                activeIcon: Icon(Icons.verified),
                label: 'Onaylı Dosyalar',
              ),
              BottomNavigationBarItem(
                icon: Icon(Icons.person_outline),
                activeIcon: Icon(Icons.person),
                label: 'Profil',
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPendingTab(
    List<TriageResult> pendingReports,
    int confirmedCount,
  ) {
    final redPriorityCount = pendingReports.where((r) => r.isRed).length;

    return SafeArea(
      child: RefreshIndicator(
        color: AppColors.primarySlate,
        onRefresh: _loadReports,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Mühendis Paneli',
                              style: Theme.of(context).textTheme.headlineMedium,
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
                      const NotificationBellButton(),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: _EngineerStatBox(
                          label: 'Bekleyen',
                          value: '${pendingReports.length}',
                          color: AppColors.primaryText,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _EngineerStatBox(
                          label: 'Kırmızı Öncelik',
                          value: '$redPriorityCount',
                          color: AppColors.criticalRed,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _EngineerStatBox(
                          label: 'Onaylanan',
                          value: '$confirmedCount',
                          color: const Color(0xFF1E40AF),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEFF6FF),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFBFDBFE)),
                    ),
                    child: const Row(
                      children: [
                        Icon(
                          Icons.verified_user_outlined,
                          size: 18,
                          color: Color(0xFF1E40AF),
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Dosyaya dokunarak fotoğrafları inceleyin ve nihai triyaj kodunu onaylayın.',
                            style: TextStyle(
                              fontSize: 12,
                              color: Color(0xFF1E3A8A),
                              height: 1.35,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.only(right: 12),
                    child: Row(
                      children: [
                        for (final entry in [
                          ('ALL', 'Tümü (${pendingReports.length})'),
                          (
                            'RED',
                            'Kırmızı (${pendingReports.where((r) => r.isRed).length})'
                          ),
                          (
                            'YELLOW',
                            'Sarı (${pendingReports.where((r) => r.isYellow).length})'
                          ),
                          (
                            'GREEN',
                            'Yeşil (${pendingReports.where((r) => r.isGreen).length})'
                          ),
                        ]) ...[
                          ChoiceChip(
                            label: Text(entry.$2),
                            selected: _pendingFilter == entry.$1,
                            showCheckmark: false,
                            selectedColor: AppColors.primaryText,
                            labelStyle: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: _pendingFilter == entry.$1
                                  ? Colors.white
                                  : AppColors.primaryText,
                            ),
                            onSelected: (_) =>
                                setState(() => _pendingFilter = entry.$1),
                          ),
                          const SizedBox(width: 8),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'İnceleme Bekleyen Talepler',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                      color: AppColors.primaryText,
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (_isLoading)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 32),
                      child: Center(
                        child: CircularProgressIndicator(
                          color: AppColors.primarySlate,
                        ),
                      ),
                    )
                  else if (pendingReports.isEmpty)
                    _buildEmptyBox(
                      icon: Icons.task_alt_rounded,
                      title: 'Bekleyen inceleme yok',
                      subtitle:
                          'Vatandaşlardan yeni ön değerlendirme talebi geldiğinde öncelik sırasıyla burada görünecektir.',
                    )
                  else
                    Builder(
                      builder: (_) {
                        final visible = _pendingFilter == 'ALL'
                            ? pendingReports
                            : pendingReports
                                .where((r) =>
                                    r.effectiveTriageCode == _pendingFilter)
                                .toList();
                        if (visible.isEmpty) {
                          return _buildEmptyBox(
                            icon: Icons.filter_list_off_rounded,
                            title: 'Bu filtrede bekleyen dosya yok',
                            subtitle:
                                'Diğer öncelik seviyelerini seçerek talepleri inceleyebilirsiniz.',
                          );
                        }
                        return Column(
                          children: [
                            for (int i = 0; i < visible.length; i++) ...[
                              _buildReportCard(visible[i]),
                              if (i < visible.length - 1)
                                const SizedBox(height: 8),
                            ],
                          ],
                        );
                      },
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildConfirmedTab(List<TriageResult> confirmedReports) {
    return SafeArea(
      child: RefreshIndicator(
        color: AppColors.primarySlate,
        onRefresh: _loadReports,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Onaylı Dosyalar',
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'AFAD öncelik haritasına aktarılan onaylı kayıtlar',
                    style: TextStyle(
                      fontSize: 13,
                      color: AppColors.secondaryText,
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (confirmedReports.isEmpty)
                    _buildEmptyBox(
                      icon: Icons.verified_outlined,
                      title: 'Henüz onaylı dosya yok',
                      subtitle:
                          'Onayladığınız dosyalar burada listelenir ve AFAD ekiplerine otomatik iletilir.',
                    )
                  else
                    Column(
                      children: [
                        for (int i = 0; i < confirmedReports.length; i++) ...[
                          _buildReportCard(confirmedReports[i]),
                          if (i < confirmedReports.length - 1)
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

  Widget _buildProfileTab(int pendingCount, int confirmedCount) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Mühendis Profili',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: _cardDecoration(),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.session.fullName,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primaryText,
                        ),
                      ),
                      const SizedBox(height: 6),
                      RoleBadge(
                        role: widget.session.role,
                        imoSicilNo: widget.session.imoSicilNo,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'E-posta: ${widget.session.email}',
                        style: const TextStyle(
                          fontSize: 13,
                          color: AppColors.secondaryText,
                        ),
                      ),
                      if (widget.session.phone.trim().isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          'Telefon: ${widget.session.phone}',
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppColors.secondaryText,
                          ),
                        ),
                      ],
                      const Divider(),
                      Row(
                        children: [
                          Icon(
                            _isOnlineSync
                                ? Icons.cloud_done_outlined
                                : Icons.cloud_off_outlined,
                            size: 18,
                            color: _isOnlineSync
                                ? AppColors.safeGreen
                                : AppColors.cautionAmber,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _isOnlineSync
                                  ? 'Sunucu senkronizasyonu aktif'
                                  : 'Çevrimdışı önbellek görüntüleniyor',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.primaryText,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Bekleyen: $pendingCount  •  Onaylanan: $confirmedCount',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppColors.secondaryText,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _loadReports,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Yenile'),
                ),
                const SizedBox(height: 10),
                ElevatedButton.icon(
                  onPressed: _confirmLogout,
                  icon: const Icon(Icons.logout_rounded, size: 18),
                  label: const Text('Çıkış Yap'),
                ),
                const SizedBox(height: 20),
                Center(
                  child: GestureDetector(
                    onLongPress: () => showServerSettingsDialog(context),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(vertical: 6, horizontal: 12),
                      child: Text(
                        'CrisisTriage-AI v3.1',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: AppColors.secondaryText,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildReportCard(TriageResult item) {
    return Container(
      decoration: _cardDecoration(),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppTheme.cardRadius),
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => EngineerReviewScreen(
                  report: item,
                  engineerSession: widget.session,
                  onReviewed: (updated) {
                    setState(() {
                      final next = [
                        updated,
                        ..._reports.where((r) => r.id != updated.id),
                      ];
                      _reports = _sortByPriority(next);
                    });
                    _loadReports();
                  },
                ),
              ),
            );
          },
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                ReportThumbnail(report: item, size: 60, radius: 12),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.displayTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: AppColors.primaryText,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        _formatDate(item.createdAt),
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.secondaryText,
                        ),
                      ),
                      if (item.hasLocation) ...[
                        const SizedBox(height: 2),
                        Text(
                          '${item.latitude!.toStringAsFixed(4)}, ${item.longitude!.toStringAsFixed(4)}',
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: AppColors.secondaryText,
                          ),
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
                          if (item.finalTriageCode != null &&
                              item.finalTriageCode != item.resolvedAiTriageCode)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF1F5F9),
                                borderRadius: BorderRadius.circular(999),
                                border:
                                    Border.all(color: const Color(0xFFCBD5E1)),
                              ),
                              child: Text(
                                'AI: ${item.resolvedAiTriageCode}',
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.secondaryText,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: AppColors.secondaryText,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyBox({
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: _cardDecoration(),
      child: Column(
        children: [
          Icon(icon, size: 36, color: AppColors.secondaryText),
          const SizedBox(height: 10),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: AppColors.primaryText,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 12.5,
              color: AppColors.secondaryText,
              height: 1.4,
            ),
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

class _EngineerStatBox extends StatelessWidget {
  const _EngineerStatBox({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFCBD5E1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
              color: AppColors.secondaryText,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: color,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
