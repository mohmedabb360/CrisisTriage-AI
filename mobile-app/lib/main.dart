import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

void main() {
  runApp(const CrisisTriageApp());
}

class CrisisTriageApp extends StatelessWidget {
  const CrisisTriageApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'CrisisTriage-AI',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.red.shade800),
        useMaterial3: true,
      ),
      home: const TriageHomePage(),
    );
  }
}

class TriageHomePage extends StatefulWidget {
  const TriageHomePage({super.key});

  @override
  State<TriageHomePage> createState() => _TriageHomePageState();
}

class _TriageHomePageState extends State<TriageHomePage> {
  // ملاحظة مهمة للاتصال بالسيرفر:
  // - إذا بتجرب على محاكي الأندرويد (Emulator): اتركها 10.0.2.2
  // - إذا بتجرب على ويندوز (Windows): غيرها إلى 127.0.0.1
  // - إذا بتجرب على موبايلك الحقيقي: غيرها إلى IP اللابتوب (مثل 192.168.1.5)
  final String apiUrl = "http://192.168.1.105:8000/analyze";

  File? _selectedImage;
  final ImagePicker _picker = ImagePicker();

  // إجابات الاستبيان الأربعة
  bool _doorJammed = false;
  bool _rebarVisible = false;
  bool _xCracks = false;
  bool _buildingTilted = false;

  bool _isLoading = false;
  Map<String, dynamic>? _result;
  String? _errorMessage;

  Future<void> _pickImage(ImageSource source) async {
    final XFile? pickedFile = await _picker.pickImage(source: source);
    if (pickedFile != null) {
      setState(() {
        _selectedImage = File(pickedFile.path);
        _result = null;
        _errorMessage = null;
      });
    }
  }

  Future<void> _analyzeBuilding() async {
    if (_selectedImage == null) {
      setState(() {
        _errorMessage = "Lütfen önce bir kolon/duvar fotoğrafı seçin.";
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _result = null;
    });

    try {
      var request = http.MultipartRequest('POST', Uri.parse(apiUrl));

      // إرفاق الصورة
      request.files.add(
        await http.MultipartFile.fromPath('image', _selectedImage!.path),
      );

      // إرفاق إجابات الاستبيان
      request.fields['door_jammed'] = _doorJammed.toString();
      request.fields['rebar_visible'] = _rebarVisible.toString();
      request.fields['x_cracks'] = _xCracks.toString();
      request.fields['building_tilted'] = _buildingTilted.toString();

      var streamedResponse = await request.send();
      var response = await http.Response.fromStream(streamedResponse);

      if (response.statusCode == 200) {
        setState(() {
          _result = jsonDecode(utf8.decode(response.bodyBytes));
        });
      } else {
        setState(() {
          _errorMessage = "Sunucu hatası: ${response.statusCode}";
        });
      }
    } catch (e) {
      setState(() {
        _errorMessage =
            "Sunucuya bağlanılamadı. Backend'in çalıştığından emin olun.\n($e)";
      });
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
  }

  Color _getTriageColor(String code) {
    switch (code) {
      case "RED":
        return Colors.red.shade700;
      case "YELLOW":
        return Colors.amber.shade800;
      case "GREEN":
        return Colors.green.shade700;
      default:
        return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'CrisisTriage-AI',
          style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
        ),
        backgroundColor: Colors.red.shade800,
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 1. منطقة عرض الصورة
            Container(
              height: 220,
              decoration: BoxDecoration(
                color: Colors.grey.shade200,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.grey.shade400),
              ),
              child: _selectedImage != null
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.file(_selectedImage!, fit: BoxFit.cover),
                    )
                  : const Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.add_a_photo, size: 50, color: Colors.grey),
                          SizedBox(height: 8),
                          Text(
                            "Hasarlı kolon/duvar fotoğrafı yükleyin",
                            style: TextStyle(color: Colors.grey),
                          ),
                        ],
                      ),
                    ),
            ),
            const SizedBox(height: 12),

            // أزرار الكاميرا والاستوديو
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () => _pickImage(ImageSource.camera),
                    icon: const Icon(Icons.camera_alt),
                    label: const Text("Kamera"),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () => _pickImage(ImageSource.gallery),
                    icon: const Icon(Icons.photo_library),
                    label: const Text("Galeri"),
                  ),
                ),
              ],
            ),
            const Divider(height: 32),

            // 2. أسئلة الاستبيان السريعة
            const Text(
              "Hızlı Hasar Anketi",
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            SwitchListTile(
              title: const Text("Kapı veya pencereler sıkışmış mı?"),
              value: _doorJammed,
              onChanged: (val) => setState(() => _doorJammed = val),
            ),
            SwitchListTile(
              title: const Text("Demir donatı (inşaat demiri) görünüyor mu?"),
              value: _rebarVisible,
              onChanged: (val) => setState(() => _rebarVisible = val),
            ),
            SwitchListTile(
              title: const Text("Duvarda çapraz (X şeklinde) çatlak var mı?"),
              value: _xCracks,
              onChanged: (val) => setState(() => _xCracks = val),
            ),
            SwitchListTile(
              title: const Text("Binada gözle görülür eğilme var mı?"),
              value: _buildingTilted,
              onChanged: (val) => setState(() => _buildingTilted = val),
            ),
            const SizedBox(height: 16),

            // 3. زر التحليل
            ElevatedButton(
              onPressed: _isLoading ? null : _analyzeBuilding,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red.shade800,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
                textStyle: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              child: _isLoading
                  ? const SizedBox(
                      height: 24,
                      width: 24,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 3,
                      ),
                    )
                  : const Text("Hasar Analizi Yap"),
            ),
            const SizedBox(height: 20),

            // رسالة الخطأ إن وجدت
            if (_errorMessage != null)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.red.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.red.shade300),
                ),
                child: Text(
                  _errorMessage!,
                  style: TextStyle(color: Colors.red.shade900),
                ),
              ),

            // 4. بطاقة النتيجة النهائية
            if (_result != null) ...[
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: _getTriageColor(_result!['triage_code']),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "TRİYAJ KODU: ${_result!['triage_code']}",
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _result!['recommendation'],
                      style: const TextStyle(color: Colors.white, fontSize: 16),
                    ),
                    const Divider(color: Colors.white54, height: 24),
                    const Text(
                      "Yapay Zekâ (YOLOv8) Tespitleri:",
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    if ((_result!['ai_detections'] as List).isEmpty)
                      const Text(
                        "• Fotoğrafta belirgin yapısal çatlak tespit edilmedi.",
                        style: TextStyle(color: Colors.white),
                      )
                    else
                      ...(_result!['ai_detections'] as List).map(
                        (det) => Text(
                          "• ${det['damage_type']} (Güven: %${(det['confidence'] * 100).toStringAsFixed(0)})",
                          style: const TextStyle(color: Colors.white),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
