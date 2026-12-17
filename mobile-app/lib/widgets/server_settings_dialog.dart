import 'package:material_ui/material_ui.dart';

import '../services/api_service.dart';
import '../services/local_storage_service.dart';
import '../theme/app_theme.dart';

/// Bulut veya yerel FastAPI sunucu adresini yapılandırma penceresi.
Future<void> showServerSettingsDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (_) => const _ServerSettingsDialog(),
  );
}

class _ServerSettingsDialog extends StatefulWidget {
  const _ServerSettingsDialog();

  @override
  State<_ServerSettingsDialog> createState() => _ServerSettingsDialogState();
}

class _ServerSettingsDialogState extends State<_ServerSettingsDialog> {
  final _storageService = LocalStorageService();
  final _urlController = TextEditingController();

  bool _isLoadingInitial = true;
  bool _isTesting = false;
  bool? _testSuccess;
  String? _statusMessage;

  @override
  void initState() {
    super.initState();
    _loadCurrentUrl();
  }

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  Future<void> _loadCurrentUrl() async {
    final saved = await _storageService.getServerBaseUrl();
    if (!mounted) return;
    setState(() {
      _urlController.text = saved ?? ApiService.defaultBaseUrl;
      _isLoadingInitial = false;
    });
  }

  Future<void> _testConnection() async {
    final url = _urlController.text.trim();
    if (url.isEmpty) {
      setState(() {
        _testSuccess = false;
        _statusMessage = 'Lütfen geçerli bir sunucu adresi girin.';
      });
      return;
    }

    setState(() {
      _isTesting = true;
      _testSuccess = null;
      _statusMessage = null;
    });

    final ok = await ApiService(baseUrl: url).checkServerHealth();

    if (!mounted) return;
    setState(() {
      _isTesting = false;
      _testSuccess = ok;
      _statusMessage = ok
          ? 'Sunucu çevrimiçi ve hazır!'
          : 'Sunucuya ulaşılamadı. Adresi kontrol edin.';
    });
  }

  Future<void> _saveUrl() async {
    final raw = _urlController.text.trim();
    if (raw.isEmpty || raw == ApiService.defaultBaseUrl) {
      await _storageService.setServerBaseUrl(null);
    } else {
      await _storageService.setServerBaseUrl(raw);
    }

    if (!mounted) return;
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Sunucu adresi güncellendi.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
      ),
      title: const Row(
        children: [
          Icon(
            Icons.dns_outlined,
            size: 22,
            color: AppColors.emergencyRed,
          ),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'Sunucu Ayarları',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: AppColors.primaryText,
              ),
            ),
          ),
        ],
      ),
      content: _isLoadingInitial
          ? const SizedBox(
              height: 80,
              child: Center(
                child: CircularProgressIndicator(color: AppColors.emergencyRed),
              ),
            )
          : SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Bulut (Hugging Face) veya yerel FastAPI sunucu adresini girin.',
                    style: TextStyle(
                      fontSize: 13,
                      color: AppColors.secondaryText,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _urlController,
                    keyboardType: TextInputType.url,
                    decoration: InputDecoration(
                      labelText: 'Sunucu URL',
                      hintText: 'https://kullanici-crisistriage.hf.space',
                      filled: true,
                      fillColor: AppColors.background,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: _isTesting ? null : _testConnection,
                    icon: _isTesting
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.emergencyRed,
                            ),
                          )
                        : const Icon(Icons.wifi_tethering, size: 18),
                    label: Text(
                      _isTesting ? 'Test Ediliyor...' : 'Bağlantıyı Test Et',
                    ),
                  ),
                  if (_statusMessage != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: _testSuccess == true
                            ? AppColors.safeGreenBg
                            : AppColors.criticalRedBg,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            _testSuccess == true
                                ? Icons.check_circle_outline
                                : Icons.error_outline,
                            size: 18,
                            color: _testSuccess == true
                                ? AppColors.safeGreen
                                : AppColors.criticalRed,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _statusMessage!,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: _testSuccess == true
                                    ? const Color(0xFF003914)
                                    : AppColors.criticalRed,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
      actions: [
        TextButton(
          onPressed: () {
            setState(() {
              _urlController.text = ApiService.defaultBaseUrl;
              _statusMessage = null;
              _testSuccess = null;
            });
          },
          child: const Text('Varsayılan'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('İptal'),
        ),
        ElevatedButton(
          onPressed: _isLoadingInitial ? null : _saveUrl,
          style: ElevatedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          ),
          child: const Text('Kaydet'),
        ),
      ],
    );
  }
}
