import 'package:material_ui/material_ui.dart';

import '../services/local_storage_service.dart';
import 'afad_shell_screen.dart';
import 'engineer_shell_screen.dart';
import 'home_screen.dart';

/// Kullanıcı rolüne göre kesin arayüz yönlendirmesi yapan bileşen (Strict RBAC UI).
class RoleRouter extends StatelessWidget {
  const RoleRouter({
    super.key,
    required this.session,
    required this.onLogout,
  });

  final UserSession session;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    if (session.isEngineer) {
      return EngineerShellScreen(
        session: session,
        onLogout: onLogout,
      );
    }
    if (session.isAfad) {
      return AfadShellScreen(
        session: session,
        onLogout: onLogout,
      );
    }
    return HomeScreen(
      session: session,
      onLogout: onLogout,
    );
  }
}
