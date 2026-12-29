import 'package:material_ui/material_ui.dart';

import '../services/local_storage_service.dart';
import '../services/notification_service.dart';
import 'afad_shell_screen.dart';
import 'engineer_shell_screen.dart';
import 'home_screen.dart';

/// Kullanıcı rolüne göre kesin arayüz yönlendirmesi yapan bileşen (Strict RBAC UI).
class RoleRouter extends StatefulWidget {
  const RoleRouter({
    super.key,
    required this.session,
    required this.onLogout,
  });

  final UserSession session;
  final VoidCallback onLogout;

  @override
  State<RoleRouter> createState() => _RoleRouterState();
}

class _RoleRouterState extends State<RoleRouter> {
  @override
  void initState() {
    super.initState();
    NotificationService.instance.startForSession(widget.session);
  }

  @override
  void didUpdateWidget(covariant RoleRouter oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.session.email != widget.session.email ||
        oldWidget.session.accessToken != widget.session.accessToken) {
      NotificationService.instance.startForSession(widget.session);
    }
  }

  @override
  void dispose() {
    NotificationService.instance.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.session.isEngineer) {
      return EngineerShellScreen(
        session: widget.session,
        onLogout: widget.onLogout,
      );
    }
    if (widget.session.isAfad) {
      return AfadShellScreen(
        session: widget.session,
        onLogout: widget.onLogout,
      );
    }
    return HomeScreen(
      session: widget.session,
      onLogout: widget.onLogout,
    );
  }
}
