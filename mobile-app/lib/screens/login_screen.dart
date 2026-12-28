import 'package:material_ui/material_ui.dart';

import '../services/api_service.dart';
import '../services/local_storage_service.dart';
import '../theme/app_theme.dart';
import '../widgets/crisis_logo.dart';
import '../widgets/server_settings_dialog.dart';
import 'signup_screen.dart';

/// CrisisTriage-AI giriş ekranı (1._giri_yap.html tasarımına uyumlu).
class LoginScreen extends StatefulWidget {
  const LoginScreen({
    super.key,
    required this.onAuthSuccess,
  });

  final ValueChanged<UserSession> onAuthSuccess;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _storageService = LocalStorageService();
  final _apiService = ApiService();

  bool _obscurePassword = true;
  bool _isSubmitting = false;
  String? _loadingDemoRole;
  String? _errorMessage;

  static const List<
      ({
        String role,
        String fullName,
        String email,
        String phone,
        String password,
        String? imoSicilNo,
        IconData icon,
      })> _demoAccounts = [
    (
      role: UserRoles.citizen,
      fullName: 'Ahmet Yılmaz',
      email: 'vatandas@crisistriage.tr',
      phone: '0532 100 10 01',
      password: 'Demo1234!',
      imoSicilNo: null,
      icon: Icons.person_outline_rounded,
    ),
    (
      role: UserRoles.engineer,
      fullName: 'Kemal Kaya',
      email: 'muhendis@crisistriage.tr',
      phone: '0532 200 20 02',
      password: 'Demo1234!',
      imoSicilNo: 'İMO-48219',
      icon: Icons.engineering_rounded,
    ),
    (
      role: UserRoles.afad,
      fullName: 'Hatay AFAD Ekibi',
      email: 'afad@crisistriage.tr',
      phone: '0532 300 30 03',
      password: 'Demo1234!',
      imoSicilNo: null,
      icon: Icons.health_and_safety_outlined,
    ),
  ];

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    try {
      final session = await _apiService.login(
        email: _emailController.text,
        password: _passwordController.text,
      );
      await _storageService.saveActiveSession(session);
      await _storageService.mirrorRegisteredAccount(
        session: session,
        password: _passwordController.text,
      );

      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
      });
      widget.onAuthSuccess(session);
    } on ApiException catch (e) {
      // Sunucu aktif olarak reddettiyse (401 vb.) doğrudan hatayı göster.
      if (e.statusCode != null) {
        if (!mounted) return;
        setState(() {
          _isSubmitting = false;
          _errorMessage = e.message;
        });
        return;
      }

      // Sunucu kapalı veya çevrimdışıysa yerel yedek oturum ile devam et.
      final localResult = await _storageService.login(
        email: _emailController.text,
        password: _passwordController.text,
      );

      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
      });

      if (localResult.isSuccess && localResult.session != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Sunucuya ulaşılamadı — çevrimdışı yerel oturum açıldı.',
            ),
          ),
        );
        widget.onAuthSuccess(localResult.session!);
      } else {
        setState(() {
          _errorMessage = localResult.errorMessage ??
              'Giriş yapılamadı. Lütfen tekrar deneyin.';
        });
      }
    }
  }

  Future<void> _quickDemoLogin(
    ({
      String role,
      String fullName,
      String email,
      String phone,
      String password,
      String? imoSicilNo,
      IconData icon,
    }) demo,
  ) async {
    if (_isSubmitting || _loadingDemoRole != null) return;

    setState(() {
      _loadingDemoRole = demo.role;
      _errorMessage = null;
    });

    try {
      final session = await _apiService.login(
        email: demo.email,
        password: demo.password,
      );
      await _storageService.saveActiveSession(session);
      await _storageService.mirrorRegisteredAccount(
        session: session,
        password: demo.password,
      );
      if (!mounted) return;
      setState(() {
        _loadingDemoRole = null;
      });
      widget.onAuthSuccess(session);
    } catch (_) {
      final offlineSession = UserSession(
        fullName: demo.fullName,
        email: demo.email,
        phone: demo.phone,
        role: demo.role,
        isLoggedIn: true,
        imoSicilNo: demo.imoSicilNo,
      );
      await _storageService.saveActiveSession(offlineSession);
      await _storageService.mirrorRegisteredAccount(
        session: offlineSession,
        password: demo.password,
      );
      if (!mounted) return;
      setState(() {
        _loadingDemoRole = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Çevrimdışı demo oturumu açıldı (${demo.role}).'),
        ),
      );
      widget.onAuthSuccess(offlineSession);
    }
  }

  void _showForgotPasswordMessage() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Yerel demo modunda şifre sıfırlama desteklenmez. Yeni hesap oluşturabilirsiniz.',
        ),
      ),
    );
  }

  void _openSignup() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (routeContext) => SignupScreen(
          onAuthSuccess: (session) {
            Navigator.of(routeContext).pop();
            widget.onAuthSuccess(session);
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: constraints.maxHeight - 48,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const SizedBox(height: 16),
                        Column(
                          children: [
                            _buildBrandHeader(),
                            const SizedBox(height: 24),
                            _buildLoginCard(),
                            const SizedBox(height: 16),
                            _buildDemoLoginCard(),
                          ],
                        ),
                        const SizedBox(height: 24),
                        _buildFooter(),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildBrandHeader() {
    return const Column(
      children: [
        CrisisLogo(size: 64),
        SizedBox(height: 12),
        Text(
          'CrisisTriage-AI',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w700,
            color: AppColors.primaryText,
            letterSpacing: -0.25,
          ),
        ),
        SizedBox(height: 4),
        SizedBox(
          width: 280,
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
      ],
    );
  }

  Widget _buildLoginCard() {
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
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'E-posta Adresi',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.primaryText,
              ),
            ),
            const SizedBox(height: 6),
            TextFormField(
              controller: _emailController,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.email],
              decoration: _fieldDecoration(
                hintText: 'kemal.kaya@afad.gov.tr',
                prefixIcon: Icons.mail_outline,
              ),
              validator: (value) {
                final trimmed = (value ?? '').trim();
                if (trimmed.isEmpty) {
                  return 'E-posta adresi gereklidir.';
                }
                final emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
                if (!emailRegex.hasMatch(trimmed)) {
                  return 'Geçerli bir e-posta adresi girin.';
                }
                return null;
              },
            ),
            const SizedBox(height: 16),
            const Text(
              'Şifre',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.primaryText,
              ),
            ),
            const SizedBox(height: 6),
            TextFormField(
              controller: _passwordController,
              obscureText: _obscurePassword,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.password],
              onFieldSubmitted: (_) => _submit(),
              decoration: _fieldDecoration(
                hintText: '••••••••',
                prefixIcon: Icons.lock_outline,
                suffixIcon: IconButton(
                  onPressed: () {
                    setState(() {
                      _obscurePassword = !_obscurePassword;
                    });
                  },
                  tooltip: _obscurePassword ? 'Şifreyi göster' : 'Şifreyi gizle',
                  icon: Icon(
                    _obscurePassword
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    size: 20,
                    color: const Color(0xFF283044),
                  ),
                ),
              ),
              validator: (value) {
                final text = value ?? '';
                if (text.isEmpty) {
                  return 'Şifre gereklidir.';
                }
                if (text.length < 6) {
                  return 'Şifre en az 6 karakter olmalıdır.';
                }
                return null;
              },
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _showForgotPasswordMessage,
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.emergencyRed,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 6,
                  ),
                ),
                child: const Text(
                  'Şifremi Unuttum',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            if (_errorMessage != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: AppColors.criticalRedBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: AppColors.criticalRed.withValues(alpha: 0.4),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.error_outline,
                      color: AppColors.criticalRed,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _errorMessage!,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: AppColors.criticalRed,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            SizedBox(
              height: 52,
              child: ElevatedButton(
                onPressed: _isSubmitting ? null : _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.emergencyRed,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: _isSubmitting
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2.5,
                        ),
                      )
                    : const Text(
                        'Giriş Yap',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDemoLoginCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        border: Border.all(color: const Color(0xFFCBD5E1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              Icon(
                Icons.bolt_rounded,
                size: 18,
                color: AppColors.emergencyRed,
              ),
              SizedBox(width: 6),
              Text(
                'Hızlı Demo Girişi (Sunum Modu)',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primaryText,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'Rol bazlı arayüzleri tek dokunuşla test edin:',
            style: TextStyle(
              fontSize: 12,
              color: AppColors.secondaryText,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _demoAccounts.map((demo) {
              final isLoading = _loadingDemoRole == demo.role;
              return OutlinedButton.icon(
                onPressed: (_isSubmitting || _loadingDemoRole != null)
                    ? null
                    : () => _quickDemoLogin(demo),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  side: const BorderSide(color: Color(0xFFCBD5E1)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                icon: isLoading
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.emergencyRed,
                        ),
                      )
                    : Icon(
                        demo.icon,
                        size: 16,
                        color: AppColors.emergencyRed,
                      ),
                label: Text(
                  demo.role,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primaryText,
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildFooter() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text(
              'Hesabınız yok mu?',
              style: TextStyle(
                fontSize: 14,
                color: Color(0xFF283044),
              ),
            ),
            TextButton(
              onPressed: _openSignup,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.emergencyRed,
                padding: const EdgeInsets.symmetric(horizontal: 6),
              ),
              child: const Text(
                'Kayıt Ol',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        TextButton.icon(
          onPressed: () => showServerSettingsDialog(context),
          style: TextButton.styleFrom(
            foregroundColor: AppColors.secondaryText,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          ),
          icon: const Icon(Icons.dns_outlined, size: 16),
          label: const Text(
            'Sunucu Ayarı',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }

  InputDecoration _fieldDecoration({
    required String hintText,
    required IconData prefixIcon,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      hintText: hintText,
      filled: true,
      fillColor: AppColors.background,
      prefixIcon: Icon(
        prefixIcon,
        size: 20,
        color: const Color(0xFF283044),
      ),
      suffixIcon: suffixIcon,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.emergencyRed, width: 1.8),
      ),
    );
  }
}
