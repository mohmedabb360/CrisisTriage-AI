import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../models/triage_result.dart';
import '../services/api_service.dart';
import '../services/local_storage_service.dart';
import '../theme/app_theme.dart';
import '../widgets/report_badges.dart';
import '../widgets/server_settings_dialog.dart';
import 'result_screen.dart';

/// AFAD / Saha Ekibi rolüne özel ana kabuk ekranı.
/// Yalnızca mühendis onaylı (`ENGINEER_CONFIRMED` ve sonrası) kayıtları gösterir.
class AfadShellScreen extends StatefulWidget {
  const AfadShellScreen({
    super.key,
    required this.session,
    required this.onLogout,
  });

  final UserSession session;
  final VoidCallback onLogout;

  @override
  State<AfadShellScreen> createState() => _AfadShellScreenState();
}

class _AfadShellScreenState extends State<AfadShellScreen> {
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
  List<TriageResult> _missions = [];
  bool _isLoading = true;
  bool _isOnlineSync = false;

  @override
  void initState() {
    super.initState();
    _loadMissions();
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

  List<TriageResult> _filterAndSortForAfad(List<TriageResult> items) {
    final visible = items.where((r) => r.isVisibleToAfad).toList();
    visible.sort((a, b) {
      final sev = _severityRank(a).compareTo(_severityRank(b));
      if (sev != 0) return sev;
      return b.createdAt.compareTo(a.createdAt);
    });
    return visible;
  }

  Future<void> _loadMissions() async {
    final localItems = await _storageService.getInspectionHistory();
    if (!mounted) return;
    setState(() {
      _missions = _filterAndSortForAfad(localItems);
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
      final filtered = _filterAndSortForAfad(merged);
      if (!mounted) return;
      setState(() {
        _missions = filtered;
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
              foregroundColor: AppColors.emergencyRed,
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
    return Scaffold(
      backgroundColor: AppColors.background,
      body: IndexedStack(
        index: _currentIndex,
        children: [
          _buildPriorityMapTab(),
          _buildMissionsTab(),
          _buildProfileTab(),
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
          selectedItemColor: AppColors.emergencyRed,
          unselectedItemColor: const Color(0xFF283044),
          selectedFontSize: 12,
          unselectedFontSize: 12,
          selectedLabelStyle: const TextStyle(fontWeight: FontWeight.w600),
          items: const [
            BottomNavigationBarItem(
              icon: Icon(Icons.map_outlined),
              activeIcon: Icon(Icons.map_rounded),
              label: 'Öncelik Haritası',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.assignment_outlined),
              activeIcon: Icon(Icons.assignment_rounded),
              label: 'Saha Görevleri',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.person_outline),
              activeIcon: Icon(Icons.person),
              label: 'Profil',
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPriorityMapTab() {
    final redCount = _missions.where((m) => m.isRed).length;
    final yellowCount = _missions.where((m) => m.isYellow).length;
    final greenCount = _missions.where((m) => m.isGreen).length;
    final gpsReady = _missions.where((m) => m.hasLocation).toList();

    return SafeArea(
      child: RefreshIndicator(
        color: AppColors.emergencyRed,
        onRefresh: _loadMissions,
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
                    'Öncelik Haritası',
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 6),
                  RoleBadge(role: widget.session.role),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: _AfadStatBox(
                          label: 'Kırmızı',
                          value: '$redCount',
                          color: AppColors.criticalRed,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _AfadStatBox(
                          label: 'Sarı',
                          value: '$yellowCount',
                          color: AppColors.cautionAmber,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _AfadStatBox(
                          label: 'Yeşil',
                          value: '$greenCount',
                          color: AppColors.safeGreen,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF7ED),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFFED7AA)),
                    ),
                    child: const Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.map_rounded,
                          color: Color(0xFF9A3412),
                          size: 22,
                        ),
                        SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Sadece Mühendis Onaylı Kayıtlar',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF7C2D12),
                                ),
                              ),
                              SizedBox(height: 3),
                              Text(
                                'Onaysız vatandaş bildirimleri bu ekrandan gizlidir. Etkileşimli OpenStreetMap haritası Faz 16\'da aktif olacaktır.',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF9A3412),
                                  height: 1.35,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'Konumlu Öncelik Noktaları',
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
                          color: AppColors.emergencyRed,
                        ),
                      ),
                    )
                  else if (gpsReady.isEmpty)
                    _buildEmptyBox(
                      icon: Icons.location_off_outlined,
                      title: 'Henüz onaylı konum bulunmuyor',
                      subtitle:
                          'İnşaat mühendisleri bir raporu onayladığında konum ve öncelik bilgileri burada listelenir.',
                    )
                  else
                    Column(
                      children: [
                        for (int i = 0; i < gpsReady.length; i++) ...[
                          _buildMissionCard(gpsReady[i]),
                          if (i < gpsReady.length - 1)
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

  Widget _buildMissionsTab() {
    return SafeArea(
      child: RefreshIndicator(
        color: AppColors.emergencyRed,
        onRefresh: _loadMissions,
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
                    'Saha Görevleri',
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Öncelik sırası: Kırmızı → Sarı → Yeşil',
                    style: TextStyle(
                      fontSize: 13,
                      color: AppColors.secondaryText,
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (_missions.isEmpty)
                    _buildEmptyBox(
                      icon: Icons.assignment_turned_in_outlined,
                      title: 'Aktif saha görevi yok',
                      subtitle:
                          'Mühendis onayından geçen binalar otomatik olarak görev listenize düşer.',
                    )
                  else
                    Column(
                      children: [
                        for (int i = 0; i < _missions.length; i++) ...[
                          _buildMissionCard(_missions[i]),
                          if (i < _missions.length - 1)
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

  Widget _buildProfileTab() {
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
                  'Saha Ekibi Profili',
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
                      RoleBadge(role: widget.session.role),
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
                      const SizedBox(height: 6),
                      Text(
                        'Aktif Onaylı Görev: ${_missions.length}',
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
                  onPressed: _loadMissions,
                  icon: const Icon(Icons.sync_rounded, size: 18),
                  label: const Text('Görevleri Eşitle'),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () => showServerSettingsDialog(context),
                  icon: const Icon(Icons.dns_outlined, size: 18),
                  label: const Text('Sunucu Ayarı'),
                ),
                const SizedBox(height: 10),
                ElevatedButton.icon(
                  onPressed: _confirmLogout,
                  icon: const Icon(Icons.logout_rounded, size: 18),
                  label: const Text('Çıkış Yap'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMissionCard(TriageResult item) {
    final filePath = item.imagePath;
    final hasFile =
        filePath != null && filePath.isNotEmpty && File(filePath).existsSync();
    final engineerNote = item.engineerNote?.trim();

    return Container(
      decoration: _cardDecoration(),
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
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    width: 58,
                    height: 58,
                    color: const Color(0xFFF1F5F9),
                    child: hasFile
                        ? Image.file(File(filePath), fit: BoxFit.cover)
                        : const Icon(
                            Icons.location_city_rounded,
                            size: 26,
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
                          'GPS: ${item.latitude!.toStringAsFixed(4)}, ${item.longitude!.toStringAsFixed(4)}',
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: AppColors.secondaryText,
                          ),
                        ),
                      ],
                      if (engineerNote != null && engineerNote.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          'Mühendis Notu: $engineerNote',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                            color: Color(0xFF1E3A8A),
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

class _AfadStatBox extends StatelessWidget {
  const _AfadStatBox({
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
