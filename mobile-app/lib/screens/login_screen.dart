import 'package:material_ui/material_ui.dart';

import '../services/local_storage_service.dart';
import '../theme/app_theme.dart';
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

  bool _obscurePassword = true;
  bool _isSubmitting = false;
  String? _errorMessage;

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

    final result = await _storageService.login(
      email: _emailController.text,
      password: _passwordController.text,
    );

    if (!mounted) return;

    setState(() {
      _isSubmitting = false;
    });

    if (result.isSuccess && result.session != null) {
      widget.onAuthSuccess(result.session!);
    } else {
      setState(() {
        _errorMessage =
            result.errorMessage ?? 'Giriş yapılamadı. Lütfen tekrar deneyin.';
      });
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
    return Column(
      children: [
        Container(
          width: 64,
          height: 64,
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
          child: const Center(
            child: CustomPaint(
              size: Size(38, 38),
              painter: _CrisisLogoPainter(),
            ),
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          'CrisisTriage-AI',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w700,
            color: AppColors.primaryText,
            letterSpacing: -0.25,
          ),
        ),
        const SizedBox(height: 4),
        const SizedBox(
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

  Widget _buildFooter() {
    return Row(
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

/// HTML tasarımındaki kalkan + bina + kırmızı tarama çizgisi logosunu çizer.
class _CrisisLogoPainter extends CustomPainter {
  const _CrisisLogoPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 40.0;
    final sy = size.height / 40.0;

    final shieldPath = Path()
      ..moveTo(20 * sx, 3 * sy)
      ..lineTo(6 * sx, 8.5 * sy)
      ..lineTo(6 * sx, 19.5 * sy)
      ..cubicTo(
        6 * sx,
        28.4 * sy,
        11.97 * sx,
        36.55 * sy,
        20 * sx,
        39 * sy,
      )
      ..cubicTo(
        28.03 * sx,
        36.55 * sy,
        34 * sx,
        28.4 * sy,
        34 * sx,
        19.5 * sy,
      )
      ..lineTo(34 * sx, 8.5 * sy)
      ..close();

    final shieldFill = Paint()
      ..color = AppColors.background
      ..style = PaintingStyle.fill;
    canvas.drawPath(shieldPath, shieldFill);

    final shieldStroke = Paint()
      ..color = AppColors.primaryText
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2 * sx
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(shieldPath, shieldStroke);

    final buildingPath = Path()
      ..moveTo(14 * sx, 27 * sy)
      ..lineTo(14 * sx, 15 * sy)
      ..lineTo(20 * sx, 12 * sy)
      ..lineTo(26 * sx, 15 * sy)
      ..lineTo(26 * sx, 27 * sy)
      ..close();

    final buildingStroke = Paint()
      ..color = AppColors.primaryText
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8 * sx
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(buildingPath, buildingStroke);

    final doorPath = Path()
      ..moveTo(18 * sx, 27 * sy)
      ..lineTo(18 * sx, 22 * sy)
      ..lineTo(22 * sx, 22 * sy)
      ..lineTo(22 * sx, 27 * sy);
    canvas.drawPath(doorPath, buildingStroke);

    final scanLine = Paint()
      ..color = AppColors.emergencyRed
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4 * sx
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(8 * sx, 20 * sy),
      Offset(32 * sx, 20 * sy),
      scanLine,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
