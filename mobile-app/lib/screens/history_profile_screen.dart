import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../models/triage_result.dart';
import '../services/local_storage_service.dart';
import '../theme/app_theme.dart';
import '../widgets/report_badges.dart';
import '../widgets/server_settings_dialog.dart';
import 'result_screen.dart';

/// Geçmiş analizler ve kullanıcı profili ekranı (6._ge_mi_analizler_ve_profil.html uyumlu).
class HistoryProfileScreen extends StatefulWidget {
  const HistoryProfileScreen({
    super.key,
    required this.session,
    required this.history,
    required this.onRefresh,
    required this.onDeleteReport,
    required this.onLogout,
  });

  final UserSession session;
  final List<TriageResult> history;
  final Future<void> Function() onRefresh;
  final Future<void> Function(String reportId) onDeleteReport;
  final VoidCallback onLogout;

  @override
  State<HistoryProfileScreen> createState() => _HistoryProfileScreenState();
}

class _HistoryProfileScreenState extends State<HistoryProfileScreen> {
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

  String _selectedFilter = 'ALL';

  String _initials(String fullName) {
    final parts = fullName
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return 'CT';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  String _formatTurkishDate(DateTime date) {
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

  Future<void> _confirmDeleteReport(TriageResult item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Raporu Sil'),
        content: const Text(
          'Bu triyaj raporunu yerel geçmişten silmek istiyor musunuz?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('İptal'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: TextButton.styleFrom(
              foregroundColor: AppColors.criticalRed,
            ),
            child: const Text('Sil'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await widget.onDeleteReport(item.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Rapor geçmişten silindi.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final redCount = widget.history.where((item) => item.isRed).length;
    final yellowCount = widget.history.where((item) => item.isYellow).length;
    final greenCount = widget.history.where((item) => item.isGreen).length;

    final filteredItems = _selectedFilter == 'ALL'
        ? widget.history
        : widget.history
            .where((item) => item.effectiveTriageCode == _selectedFilter)
            .toList();

    return SafeArea(
      child: RefreshIndicator(
        color: AppColors.primarySlate,
        onRefresh: widget.onRefresh,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildProfileStrip(),
                  const SizedBox(height: 20),
                  const Text(
                    'Kayıtlı Triyaj Raporları',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: AppColors.primaryText,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _buildFilterChips(
                    totalCount: widget.history.length,
                    redCount: redCount,
                    yellowCount: yellowCount,
                    greenCount: greenCount,
                  ),
                  const SizedBox(height: 12),
                  if (filteredItems.isEmpty)
                    _buildEmptyCard()
                  else
                    Column(
                      children: [
                        for (int i = 0; i < filteredItems.length; i++) ...[
                          _buildReportCard(filteredItems[i]),
                          if (i < filteredItems.length - 1)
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

  Widget _buildProfileStrip() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: const BoxDecoration(
              color: Color(0xFFFFEDEA),
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Text(
                _initials(widget.session.fullName),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF690005),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.session.fullName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primaryText,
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
          const SizedBox(width: 8),
          Material(
            color: AppColors.surface,
            shape: const CircleBorder(
              side: BorderSide(color: Color(0xFFCBD5E1)),
            ),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => showServerSettingsDialog(context),
              child: const Tooltip(
                message: 'Sunucu Ayarları',
                child: SizedBox(
                  width: 44,
                  height: 44,
                  child: Icon(
                    Icons.dns_outlined,
                    size: 20,
                    color: AppColors.primaryText,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Material(
            color: AppColors.surface,
            shape: const CircleBorder(
              side: BorderSide(color: Color(0xFFCBD5E1)),
            ),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: _confirmLogout,
              child: const Tooltip(
                message: 'Çıkış Yap',
                child: SizedBox(
                  width: 44,
                  height: 44,
                  child: Icon(
                    Icons.logout,
                    size: 20,
                    color: AppColors.primaryText,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChips({
    required int totalCount,
    required int redCount,
    required int yellowCount,
    required int greenCount,
  }) {
    final filters = [
      (key: 'ALL', label: 'Tümü ($totalCount)'),
      (key: 'RED', label: 'Kırmızı ($redCount)'),
      (key: 'YELLOW', label: 'Sarı ($yellowCount)'),
      (key: 'GREEN', label: 'Yeşil ($greenCount)'),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.only(right: 12),
      child: Row(
        children: [
          for (int i = 0; i < filters.length; i++) ...[
            _FilterChipButton(
              label: filters[i].label,
              isSelected: _selectedFilter == filters[i].key,
              onTap: () {
                setState(() {
                  _selectedFilter = filters[i].key;
                });
              },
            ),
            if (i < filters.length - 1) const SizedBox(width: 8),
          ],
        ],
      ),
    );
  }

  Widget _buildEmptyCard() {
    final hasAnyReports = widget.history.isNotEmpty;
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: _cardDecoration(),
      child: Column(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(
              hasAnyReports
                  ? Icons.filter_list_off_outlined
                  : Icons.history_outlined,
              size: 26,
              color: AppColors.secondaryText,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            hasAnyReports
                ? 'Bu filtreye uygun rapor bulunamadı'
                : 'Henüz kayıtlı triyaj raporu yok',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AppColors.primaryText,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            hasAnyReports
                ? 'Farklı bir triyaj kodu seçerek diğer raporlarınızı görüntüleyebilirsiniz.'
                : 'Yeni bir hasar analizi yapıp kaydettiğinizde raporlarınız burada görünür.',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 13,
              color: AppColors.secondaryText,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReportCard(TriageResult item) {
    final title = item.displayTitle;
    final filePath = item.imagePath;
    final hasFile = filePath != null &&
        filePath.isNotEmpty &&
        File(filePath).existsSync();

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
          onLongPress: () => _confirmDeleteReport(item),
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
                const SizedBox(width: 8),
                const Icon(
                  Icons.chevron_right,
                  size: 22,
                  color: AppColors.secondaryText,
                ),
              ],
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
          color: AppColors.primaryText.withValues(alpha: 0.06),
          blurRadius: 8,
          offset: const Offset(0, 2),
        ),
      ],
    );
  }
}

class _FilterChipButton extends StatelessWidget {
  const _FilterChipButton({
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: isSelected ? AppColors.primaryText : AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(999),
        side: isSelected
            ? BorderSide.none
            : const BorderSide(color: Color(0xFFCBD5E1)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 38),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: isSelected ? Colors.white : AppColors.primaryText,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
