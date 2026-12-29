import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../models/triage_result.dart';
import '../services/api_service.dart';
import '../services/local_storage_service.dart';
import '../services/location_service.dart';
import '../theme/app_theme.dart';
import '../widgets/notifications_sheet.dart';
import '../widgets/report_badges.dart';
import '../widgets/report_thumbnail.dart';
import '../widgets/server_settings_dialog.dart';
import 'afad_mission_detail_screen.dart';

/// AFAD / Saha Ekibi rolüne özel ana kabuk ekranı (OpenStreetMap Öncelik Haritası + Görevler).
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
  static const LatLng _turkeyCenter = LatLng(39.0, 35.2);
  static const double _turkeyZoom = 5.6;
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
  final _locationService = LocationService();
  final _mapController = MapController();

  int _currentIndex = 0;
  List<TriageResult> _missions = [];
  bool _isLoading = true;
  bool _isOnlineSync = false;
  bool _mapReady = false;
  bool _hasAutoCenteredOnData = false;
  double? _teamLat;
  double? _teamLng;

  @override
  void initState() {
    super.initState();
    _loadMissions();
    _fetchTeamLocationSilently();
  }

  void _centerMapSmart({bool force = false}) {
    if (!_mapReady) return;
    final pinnedMissions = _missions.where((m) => m.hasLocation).toList();
    if (pinnedMissions.length >= 2) {
      final bounds = LatLngBounds.fromPoints(
        pinnedMissions.map((m) => LatLng(m.latitude!, m.longitude!)).toList(),
      );
      _mapController.fitCamera(
        CameraFit.bounds(
          bounds: bounds,
          padding: const EdgeInsets.all(56),
          maxZoom: 15.0,
        ),
      );
      _hasAutoCenteredOnData = true;
    } else if (pinnedMissions.length == 1) {
      _mapController.move(
        LatLng(pinnedMissions.first.latitude!, pinnedMissions.first.longitude!),
        14.0,
      );
      _hasAutoCenteredOnData = true;
    } else if (_teamLat != null && _teamLng != null) {
      _mapController.move(LatLng(_teamLat!, _teamLng!), 12.5);
    } else if (force) {
      _mapController.move(_turkeyCenter, _turkeyZoom);
    }
  }

  Future<void> _fetchTeamLocationSilently() async {
    final res = await _locationService.getCurrentLocation();
    if (!mounted || !res.isSuccess) return;
    setState(() {
      _teamLat = res.latitude;
      _teamLng = res.longitude;
      _missions = _filterAndSortForAfad(_missions);
    });
    if (!_hasAutoCenteredOnData) {
      _centerMapSmart();
    }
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

  double? _distanceMeters(TriageResult item) {
    if (_teamLat == null || _teamLng == null || !item.hasLocation) return null;
    return Geolocator.distanceBetween(
      _teamLat!,
      _teamLng!,
      item.latitude!,
      item.longitude!,
    );
  }

  String? _formatDistance(TriageResult item) {
    final meters = _distanceMeters(item);
    if (meters == null) return null;
    if (meters >= 1000) {
      return '${(meters / 1000).toStringAsFixed(1)} km';
    }
    return '${meters.round()} m';
  }

  List<TriageResult> _filterAndSortForAfad(List<TriageResult> items) {
    final visible = items.where((r) => r.isVisibleToAfad).toList();
    visible.sort((a, b) {
      final sev = _severityRank(a).compareTo(_severityRank(b));
      if (sev != 0) return sev;
      final distA = _distanceMeters(a);
      final distB = _distanceMeters(b);
      if (distA != null && distB != null) {
        return distA.compareTo(distB);
      }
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
      _centerMapSmart();
    } catch (_) {
      if (!mounted) return;
      setState(() => _isOnlineSync = false);
      if (!_hasAutoCenteredOnData) {
        _centerMapSmart();
      }
    }
  }

  void _openMissionDetail(TriageResult mission) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AfadMissionDetailScreen(
          mission: mission,
          afadSession: widget.session,
          onUpdated: (updated) {
            setState(() {
              final next = [
                updated,
                ..._missions.where((m) => m.id != updated.id),
              ];
              _missions = _filterAndSortForAfad(next);
            });
            _loadMissions();
          },
        ),
      ),
    );
  }

  void _showPinPreview(TriageResult mission) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => Container(
        margin: const EdgeInsets.all(12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(18),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.14),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      mission.displayTitle,
                      style: const TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primaryText,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(sheetContext).pop(),
                    icon: const Icon(Icons.close_rounded, size: 20),
                  ),
                ],
              ),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  TriageCodePill(code: mission.effectiveTriageCode),
                  WorkflowStatusPill(status: mission.workflowStatus),
                  if (_formatDistance(mission) != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        _formatDistance(mission)!,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                ],
              ),
              if (mission.engineerNote != null &&
                  mission.engineerNote!.trim().isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  'Mühendis Notu: ${mission.engineerNote!.trim()}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: Color(0xFF1E3A8A),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              SizedBox(
                height: 46,
                child: ElevatedButton.icon(
                  onPressed: () {
                    Navigator.of(sheetContext).pop();
                    _openMissionDetail(mission);
                  },
                  icon: const Icon(Icons.open_in_new_rounded, size: 18),
                  label: const Text('Görev Detayına Git'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _focusMyLocation() async {
    final res = await _locationService.getCurrentLocation();
    if (!mounted) return;
    if (!res.isSuccess || res.latitude == null || res.longitude == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res.errorMessage ?? 'Konum alınamadı.'),
        ),
      );
      return;
    }
    setState(() {
      _teamLat = res.latitude;
      _teamLng = res.longitude;
      _missions = _filterAndSortForAfad(_missions);
    });
    _mapController.move(LatLng(res.latitude!, res.longitude!), 13.5);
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
            selectedItemColor: AppColors.primarySlate,
            unselectedItemColor: AppColors.secondaryText,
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
      ),
    );
  }

  Widget _buildPriorityMapTab() {
    final redCount = _missions.where((m) => m.isRed).length;
    final yellowCount = _missions.where((m) => m.isYellow).length;
    final greenCount = _missions.where((m) => m.isGreen).length;
    final pinnedMissions = _missions.where((m) => m.hasLocation).toList();

    final initialCenter = pinnedMissions.isNotEmpty
        ? LatLng(
            pinnedMissions.first.latitude!,
            pinnedMissions.first.longitude!,
          )
        : (_teamLat != null && _teamLng != null
            ? LatLng(_teamLat!, _teamLng!)
            : _turkeyCenter);

    return SafeArea(
      child: Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: initialCenter,
              initialZoom: pinnedMissions.isNotEmpty ? 13.0 : _turkeyZoom,
              onMapReady: () {
                _mapReady = true;
                _centerMapSmart(force: true);
              },
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.crisistriage.app',
              ),
              MarkerLayer(
                markers: [
                  for (final mission in pinnedMissions)
                    Marker(
                      point: LatLng(mission.latitude!, mission.longitude!),
                      width: 44,
                      height: 44,
                      child: GestureDetector(
                        onTap: () => _showPinPreview(mission),
                        child: Container(
                          decoration: BoxDecoration(
                            color: AppTheme.triageColor(
                              mission.effectiveTriageCode,
                            ),
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2.5),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.28),
                                blurRadius: 8,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: Icon(
                            AppTheme.triageIcon(mission.effectiveTriageCode),
                            color: Colors.white,
                            size: 22,
                          ),
                        ),
                      ),
                    ),
                  if (_teamLat != null && _teamLng != null)
                    Marker(
                      point: LatLng(_teamLat!, _teamLng!),
                      width: 24,
                      height: 24,
                      child: Container(
                        decoration: BoxDecoration(
                          color: const Color(0xFF2563EB),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 3),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
          Positioned(
            top: 12,
            left: 12,
            right: 12,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.surface.withValues(alpha: 0.96),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFCBD5E1)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.08),
                    blurRadius: 10,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'AFAD Öncelik Haritası',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primaryText,
                          ),
                        ),
                      ),
                      const NotificationBellButton(compact: true),
                      const SizedBox(width: 4),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'Yenile',
                        onPressed: () async {
                          await _loadMissions();
                          _centerMapSmart(force: true);
                        },
                        icon: const Icon(Icons.refresh_rounded, size: 20),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      _MapCountChip(
                        label: 'Kırmızı: $redCount',
                        color: AppColors.criticalRed,
                        bg: AppColors.criticalRedBg,
                      ),
                      _MapCountChip(
                        label: 'Sarı: $yellowCount',
                        color: AppColors.cautionAmber,
                        bg: AppColors.cautionAmberBg,
                      ),
                      _MapCountChip(
                        label: 'Yeşil: $greenCount',
                        color: AppColors.safeGreen,
                        bg: AppColors.safeGreenBg,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (!_isLoading && pinnedMissions.isEmpty)
            Positioned(
              left: 16,
              right: 16,
              bottom: 18,
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.surface.withValues(alpha: 0.96),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFCBD5E1)),
                ),
                child: const Text(
                  'Henüz mühendis onaylı konumlu kayıt yok. Onaylanan binalar haritada otomatik olarak pinlenir.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: AppColors.secondaryText,
                  ),
                ),
              ),
            ),
          Positioned(
            right: 14,
            bottom: pinnedMissions.isEmpty ? 88 : 18,
            child: FloatingActionButton.small(
              heroTag: 'afad_my_loc',
              backgroundColor: AppColors.surface,
              foregroundColor: AppColors.primarySlate,
              onPressed: _focusMyLocation,
              child: const Icon(Icons.my_location_rounded),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMissionsTab() {
    return SafeArea(
      child: RefreshIndicator(
        color: AppColors.primarySlate,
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
                    'Öncelik sırası: Kırmızı → Sarı → Yeşil ve mesafe',
                    style: TextStyle(
                      fontSize: 13,
                      color: AppColors.secondaryText,
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (_isLoading)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 32),
                      child: Center(
                        child: CircularProgressIndicator(
                          color: AppColors.primarySlate,
                        ),
                      ),
                    )
                  else if (_missions.isEmpty)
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

  Widget _buildMissionCard(TriageResult item) {
    final engineerNote = item.engineerNote?.trim();
    final dist = _formatDistance(item);

    return Container(
      decoration: _cardDecoration(),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppTheme.cardRadius),
          onTap: () => _openMissionDetail(item),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ReportThumbnail(
                  report: item,
                  size: 58,
                  radius: 12,
                  fallbackIcon: Icons.location_city_rounded,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              item.displayTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: AppColors.primaryText,
                              ),
                            ),
                          ),
                          if (dist != null) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFEFF6FF),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                dist,
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF1E40AF),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        _formatDate(item.createdAt),
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.secondaryText,
                        ),
                      ),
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

class _MapCountChip extends StatelessWidget {
  const _MapCountChip({
    required this.label,
    required this.color,
    required this.bg,
  });

  final String label;
  final Color color;
  final Color bg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}
