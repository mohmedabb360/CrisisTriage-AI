import 'package:material_ui/material_ui.dart';

import '../services/api_service.dart';
import '../services/local_storage_service.dart';
import '../theme/app_theme.dart';

/// CrisisTriage-AI yeni hesap oluşturma ekranı (2._kay_t_ol.html tasarımına uyumlu).
class SignupScreen extends StatefulWidget {
  const SignupScreen({
    super.key,
    required this.onAuthSuccess,
  });

  final ValueChanged<UserSession> onAuthSuccess;

  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _fullNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  final _imoSicilController = TextEditingController();
  final _storageService = LocalStorageService();
  final _apiService = ApiService();

  String _selectedRole = UserRoles.citizen;
  bool _obscurePassword = true;
  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void dispose() {
    _fullNameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _passwordController.dispose();
    _imoSicilController.dispose();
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

    final imoValue = _selectedRole == UserRoles.engineer
        ? _imoSicilController.text.trim()
        : null;

    try {
      final session = await _apiService.register(
        fullName: _fullNameController.text,
        email: _emailController.text,
        phone: _phoneController.text,
        role: _selectedRole,
        password: _passwordController.text,
        imoSicilNo: imoValue,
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
      if (e.statusCode != null) {
        if (!mounted) return;
        setState(() {
          _isSubmitting = false;
          _errorMessage = e.message;
        });
        return;
      }

      // Sunucu çevrimdışıysa yerel kayıt ile devam et.
      final localResult = await _storageService.registerUser(
        fullName: _fullNameController.text,
        email: _emailController.text,
        phone: _phoneController.text,
        role: _selectedRole,
        password: _passwordController.text,
        imoSicilNo: imoValue,
      );

      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
      });

      if (localResult.isSuccess && localResult.session != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Sunucuya ulaşılamadı — hesap yerel olarak oluşturuldu.',
            ),
          ),
        );
        widget.onAuthSuccess(localResult.session!);
      } else {
        setState(() {
          _errorMessage = localResult.errorMessage ??
              'Kayıt oluşturulamadı. Lütfen tekrar deneyin.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildHeader(context),
                  const SizedBox(height: 16),
                  _buildFormCard(),
                  const SizedBox(height: 20),
                  _buildFooter(context),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Row(
      children: [
        Material(
          color: AppColors.surface,
          shape: const CircleBorder(
            side: BorderSide(color: Color(0xFFCBD5E1)),
          ),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: () => Navigator.of(context).pop(),
            child: const SizedBox(
              width: 44,
              height: 44,
              child: Icon(
                Icons.arrow_back,
                size: 20,
                color: AppColors.primaryText,
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Yeni Hesap Oluştur',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primaryText,
                  letterSpacing: -0.2,
                ),
              ),
              SizedBox(height: 2),
              Text(
                'CrisisTriage-AI saha triyaj ağına katılın',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: AppColors.secondaryText,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildFormCard() {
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
            _buildFieldLabel('Ad Soyad'),
            const SizedBox(height: 4),
            TextFormField(
              controller: _fullNameController,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.name],
              decoration: _fieldDecoration(
                hintText: 'Kemal Kaya',
                prefixIcon: Icons.person_outline,
              ),
              validator: (value) {
                if ((value ?? '').trim().isEmpty) {
                  return 'Ad soyad gereklidir.';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            _buildFieldLabel('E-posta'),
            const SizedBox(height: 4),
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
            const SizedBox(height: 12),
            _buildFieldLabel('Telefon Numarası'),
            const SizedBox(height: 4),
            TextFormField(
              controller: _phoneController,
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.telephoneNumber],
              decoration: _fieldDecoration(
                hintText: '0532 410 22 85',
                prefixIcon: Icons.call_outlined,
              ),
              validator: (value) {
                final digitsOnly =
                    (value ?? '').replaceAll(RegExp(r'\D'), '');
                if (digitsOnly.length < 10) {
                  return 'Geçerli bir telefon numarası girin.';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            _buildFieldLabel('Şifre'),
            const SizedBox(height: 4),
            TextFormField(
              controller: _passwordController,
              obscureText: _obscurePassword,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.newPassword],
              decoration: _fieldDecoration(
                hintText: 'En az 8 karakter',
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
                if (text.length < 8) {
                  return 'Şifre en az 8 karakter olmalıdır.';
                }
                return null;
              },
            ),
            const SizedBox(height: 16),
            _buildFieldLabel('Kullanıcı Rolü'),
            const SizedBox(height: 6),
            _buildRoleSelector(),
            if (_selectedRole == UserRoles.engineer) ...[
              const SizedBox(height: 14),
              _buildFieldLabel('İMO Sicil No'),
              const SizedBox(height: 4),
              TextFormField(
                controller: _imoSicilController,
                textCapitalization: TextCapitalization.characters,
                textInputAction: TextInputAction.done,
                decoration: _fieldDecoration(
                  hintText: 'Örn: İMO-48219',
                  prefixIcon: Icons.badge_outlined,
                ),
                validator: (value) {
                  if (_selectedRole != UserRoles.engineer) return null;
                  if ((value ?? '').trim().isEmpty) {
                    return 'İnşaat Mühendisi kaydı için İMO Sicil No zorunludur.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 4),
              const Text(
                'Mühendis onayları bu sicil numarası ile kayıt altına alınır.',
                style: TextStyle(
                  fontSize: 11.5,
                  color: AppColors.secondaryText,
                ),
              ),
            ],
            const SizedBox(height: 20),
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
                  backgroundColor: AppColors.primarySlate,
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
                        'Kayıt Ol',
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

  Widget _buildRoleSelector() {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFCBD5E1)),
      ),
      child: Row(
        children: UserRoles.all.map((role) {
          final isSelected = _selectedRole == role;
          return Expanded(
            child: GestureDetector(
              onTap: () {
                setState(() {
                  _selectedRole = role;
                });
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                curve: Curves.easeOut,
                constraints: const BoxConstraints(minHeight: 44),
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                decoration: BoxDecoration(
                  color: isSelected ? AppColors.surface : Colors.transparent,
                  borderRadius: BorderRadius.circular(8),
                  border: isSelected
                      ? Border.all(color: const Color(0xFFCBD5E1))
                      : null,
                  boxShadow: isSelected
                      ? [
                          BoxShadow(
                            color:
                                AppColors.primaryText.withValues(alpha: 0.05),
                            blurRadius: 3,
                            offset: const Offset(0, 1),
                          ),
                        ]
                      : null,
                ),
                child: Center(
                  child: Text(
                    role,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.2,
                      fontWeight:
                          isSelected ? FontWeight.w600 : FontWeight.w500,
                      color: isSelected
                          ? AppColors.primarySlate
                          : AppColors.secondaryText,
                    ),
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildFooter(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Text(
          'Zaten hesabınız var mı?',
          style: TextStyle(
            fontSize: 14,
            color: AppColors.secondaryText,
          ),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          style: TextButton.styleFrom(
            foregroundColor: AppColors.primarySlate,
            padding: const EdgeInsets.symmetric(horizontal: 6),
          ),
          child: const Text(
            'Giriş Yap',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildFieldLabel(String text) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: AppColors.primaryText,
      ),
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
        borderSide: const BorderSide(color: AppColors.primarySlate, width: 1.8),
      ),
    );
  }
}
