import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/triage_result.dart';
import '../services/local_storage_service.dart';
import '../theme/app_theme.dart';

/// KIRMIZI / SARI / YEŞİL triyaj kodu rozeti.
class TriageCodePill extends StatelessWidget {
  const TriageCodePill({
    super.key,
    required this.code,
    this.compact = false,
  });

  final String code;
  final bool compact;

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
        icon = Icons.dangerous_rounded;
      case 'YELLOW':
        bg = const Color(0xFFFEF3C7);
        fg = const Color(0xFF92400E);
        label = 'SARI';
        icon = Icons.warning_amber_rounded;
      case 'GREEN':
        bg = const Color(0xFFDCFCE7);
        fg = const Color(0xFF14532D);
        label = 'YEŞİL';
        icon = Icons.check_circle_rounded;
      default:
        bg = AppColors.border;
        fg = AppColors.primaryText;
        label = normalized.isEmpty ? 'BELİRSİZ' : normalized;
        icon = Icons.help_outline_rounded;
    }

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 7 : 8,
        vertical: compact ? 3 : 4,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: compact ? 12 : 13, color: fg),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: compact ? 10 : 11,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}

/// Raporun iş akışı durumunu (State Machine) gösteren rozet.
class WorkflowStatusPill extends StatelessWidget {
  const WorkflowStatusPill({
    super.key,
    required this.status,
    this.compact = false,
  });

  final String status;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final normalized = WorkflowStatus.normalize(status);
    late final Color bg;
    late final Color fg;
    late final Color borderColor;
    late final IconData icon;

    switch (normalized) {
      case WorkflowStatus.engineerConfirmed:
        bg = const Color(0xFFEFF6FF);
        fg = const Color(0xFF1E40AF);
        borderColor = const Color(0xFFBFDBFE);
        icon = Icons.verified_outlined;
      case WorkflowStatus.fieldInProgress:
        bg = const Color(0xFFFFF7ED);
        fg = const Color(0xFF9A3412);
        borderColor = const Color(0xFFFED7AA);
        icon = Icons.local_shipping_outlined;
      case WorkflowStatus.fieldCompleted:
        bg = const Color(0xFFECFDF5);
        fg = const Color(0xFF065F46);
        borderColor = const Color(0xFFA7F3D0);
        icon = Icons.task_alt_rounded;
      case WorkflowStatus.pendingReview:
      default:
        bg = const Color(0xFFF1F5F9);
        fg = const Color(0xFF334155);
        borderColor = const Color(0xFFCBD5E1);
        icon = Icons.hourglass_top_rounded;
    }

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 7 : 8,
        vertical: compact ? 2.5 : 3.5,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: compact ? 12 : 13, color: fg),
          const SizedBox(width: 4),
          Text(
            WorkflowStatus.labelTr(normalized),
            style: TextStyle(
              fontSize: compact ? 10 : 11,
              fontWeight: FontWeight.w600,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}

/// Standartlaştırılmış kullanıcı rolü rozeti (opsiyonel İMO Sicil No ile).
class RoleBadge extends StatelessWidget {
  const RoleBadge({
    super.key,
    required this.role,
    this.imoSicilNo,
  });

  final String role;
  final String? imoSicilNo;

  IconData _iconForRole(String normalizedRole) {
    switch (normalizedRole) {
      case UserRoles.engineer:
        return Icons.engineering_rounded;
      case UserRoles.afad:
        return Icons.health_and_safety_outlined;
      default:
        return Icons.person_outline_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final normalized = UserRoles.normalize(role);
    final cleanedImo = imoSicilNo?.trim();
    final hasImo = cleanedImo != null && cleanedImo.isNotEmpty;

    return Wrap(
      spacing: 6,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: const Color(0xFFCBD5E1)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                _iconForRole(normalized),
                size: 14,
                color: AppColors.emergencyRed,
              ),
              const SizedBox(width: 5),
              Text(
                normalized,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF283044),
                ),
              ),
            ],
          ),
        ),
        if (hasImo)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFFEFF6FF),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: const Color(0xFFBFDBFE)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.badge_outlined,
                  size: 13,
                  color: Color(0xFF1E40AF),
                ),
                const SizedBox(width: 4),
                Text(
                  cleanedImo,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF1E40AF),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Ana ekranlarda geri tuşuna basıldığında çıkış onay penceresi gösterir.
Future<bool> showExitConfirmDialog(BuildContext context) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
      ),
      title: const Text(
        'Çıkış',
        style: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: AppColors.primaryText,
        ),
      ),
      content: const Text(
        'Uygulamadan çıkmak istiyor musunuz?',
        style: TextStyle(fontSize: 14, color: AppColors.primaryText),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('İptal'),
        ),
        ElevatedButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primarySlate,
            foregroundColor: Colors.white,
          ),
          child: const Text('Çıkış'),
        ),
      ],
    ),
  );
  return result == true;
}

/// 112 / AFAD acil yardım ve deprem güvenliği penceresini gösterir.
Future<void> showEmergencyDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
      ),
      title: const Row(
        children: [
          Icon(
            Icons.emergency_rounded,
            color: AppColors.criticalRed,
            size: 24,
          ),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              '112 Acil Yardım',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: AppColors.primaryText,
              ),
            ),
          ),
        ],
      ),
      content: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.criticalRedBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: AppColors.criticalRed.withValues(alpha: 0.35),
          ),
        ),
        child: const Text(
          '• Hasarlı binalara girmeyin.\n'
          '• Asansör kullanmayın.\n'
          '• Açık ve güvenli alanda bekleyin.\n'
          '• Acil durumda hemen 112\'yi arayın.',
          style: TextStyle(
            fontSize: 13,
            height: 1.5,
            color: Color(0xFF450A0A),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('Kapat'),
        ),
        ElevatedButton.icon(
          onPressed: () async {
            final uri = Uri(scheme: 'tel', path: '112');
            var launched = false;
            try {
              launched = await launchUrl(
                uri,
                mode: LaunchMode.externalApplication,
              );
            } catch (_) {
              launched = false;
            }
            if (!dialogContext.mounted) return;
            Navigator.of(dialogContext).pop();
            if (!launched) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Arama ekranı açılamadı.'),
                ),
              );
            }
          },
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.emergencyRed,
            foregroundColor: Colors.white,
          ),
          icon: const Icon(Icons.phone_in_talk_rounded, size: 18),
          label: const Text('112 Acil Ara'),
        ),
      ],
    ),
  );
}
