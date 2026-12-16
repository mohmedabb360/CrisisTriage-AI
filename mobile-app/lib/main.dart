import 'package:material_ui/material_ui.dart';

import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
import 'services/local_storage_service.dart';
import 'theme/app_theme.dart';

void main() {
  runApp(const CrisisTriageApp());
}

/// CrisisTriage-AI ana uygulama kökü.
class CrisisTriageApp extends StatelessWidget {
  const CrisisTriageApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'CrisisTriage-AI',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      home: const AuthGate(),
    );
  }
}

/// Yerel oturumu kontrol ederek uygun başlangıç ekranını gösterir.
class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  final _storageService = LocalStorageService();

  bool _isLoading = true;
  UserSession? _session;

  @override
  void initState() {
    super.initState();
    _restoreSession();
  }

  Future<void> _restoreSession() async {
    final session = await _storageService.getActiveSession();
    if (!mounted) return;
    setState(() {
      _session = session;
      _isLoading = false;
    });
  }

  void _handleAuthSuccess(UserSession session) {
    setState(() {
      _session = session;
    });
  }

  Future<void> _handleLogout() async {
    await _storageService.logout();
    if (!mounted) return;
    setState(() {
      _session = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        backgroundColor: AppColors.background,
        body: Center(
          child: CircularProgressIndicator(color: AppColors.emergencyRed),
        ),
      );
    }

    if (_session == null) {
      return LoginScreen(onAuthSuccess: _handleAuthSuccess);
    }

    return HomeScreen(
      session: _session!,
      onLogout: _handleLogout,
    );
  }
}
