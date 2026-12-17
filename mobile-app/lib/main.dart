import 'package:material_ui/material_ui.dart';

import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
import 'services/local_storage_service.dart';
import 'theme/app_theme.dart';
import 'widgets/crisis_logo.dart';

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

/// Açılışta markalı karşılama ekranını gösterip yerel oturumu kontrol eder.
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
    final results = await Future.wait([
      _storageService.getActiveSession(),
      Future<void>.delayed(const Duration(milliseconds: 700)),
    ]);

    if (!mounted) return;
    setState(() {
      _session = results.first as UserSession?;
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
      return const _SplashView();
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

class _SplashView extends StatelessWidget {
  const _SplashView();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Spacer(),
                const CrisisLogo(size: 84),
                const SizedBox(height: 18),
                const Text(
                  'CrisisTriage-AI',
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primaryText,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 6),
                const SizedBox(
                  width: 260,
                  child: Text(
                    'Yapay Zekâ Destekli Hızlı Yapısal Hasar Tespiti',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14,
                      color: Color(0xFF283044),
                      height: 1.4,
                    ),
                  ),
                ),
                const Spacer(),
                SizedBox(
                  width: 140,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: const LinearProgressIndicator(
                      minHeight: 4,
                      color: AppColors.emergencyRed,
                      backgroundColor: AppColors.border,
                    ),
                  ),
                ),
                const SizedBox(height: 36),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
