import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../models/triage_result.dart';

/// Triyaj sonucunu paylaşılabilir profesyonel bir PDF dosyasına dönüştüren servis.
class PdfReportService {
  static const List<String> _turkishMonths = [
    'Oca',
    'Şub',
    'Mar',
    'Nis',
    'May',
    'Haz',
    'Tem',
    'Ağu',
    'Eyl',
    'Eki',
    'Kas',
    'Ara',
  ];

  String _formatDate(DateTime date) {
    final month = _turkishMonths[date.month - 1];
    final hour = date.hour.toString().padLeft(2, '0');
    final minute = date.minute.toString().padLeft(2, '0');
    return '${date.day} $month ${date.year}, $hour:$minute';
  }

  String _shortReportId(String rawId) {
    final digits = rawId.replaceAll(RegExp(r'\D'), '');
    if (digits.length >= 4) {
      return digits.substring(digits.length - 4);
    }
    if (rawId.length >= 4) {
      return rawId.substring(rawId.length - 4).toUpperCase();
    }
    return rawId.padLeft(4, '0').toUpperCase();
  }

  String _asciiFallback(String input) {
    const map = {
      'ç': 'c',
      'Ç': 'C',
      'ğ': 'g',
      'Ğ': 'G',
      'ı': 'i',
      'İ': 'I',
      'ö': 'o',
      'Ö': 'O',
      'ş': 's',
      'Ş': 'S',
      'ü': 'u',
      'Ü': 'U',
    };
    final buffer = StringBuffer();
    for (final rune in input.runes) {
      final ch = String.fromCharCode(rune);
      buffer.write(map[ch] ?? ch);
    }
    return buffer.toString();
  }

  ({PdfColor banner, PdfColor softBg, String title, String subtitle})
      _triagePalette(String code) {
    switch (code.trim().toUpperCase()) {
      case 'RED':
        return (
          banner: PdfColor.fromHex('#DC2626'),
          softBg: PdfColor.fromHex('#FFEDEA'),
          title: 'TRİYAJ KODU: KIRMIZI',
          subtitle: 'Yüksek Risk — Binayı Derhal Tahliye Edin',
        );
      case 'YELLOW':
        return (
          banner: PdfColor.fromHex('#D97706'),
          softBg: PdfColor.fromHex('#FFEDE3'),
          title: 'TRİYAJ KODU: SARI',
          subtitle: 'Orta Risk — Yetkili Mühendis Onayı Beklenmeli',
        );
      case 'GREEN':
      default:
        return (
          banner: PdfColor.fromHex('#16A34A'),
          softBg: PdfColor.fromHex('#C5FFC8'),
          title: 'TRİYAJ KODU: YEŞİL',
          subtitle: 'Düşük Risk — Ön Değerlendirme Güvenli',
        );
    }
  }

  /// Verilen [TriageResult] için geçici dizinde PDF dosyası oluşturur.
  Future<File> generateReportPdf(TriageResult result) async {
    pw.Font baseFont;
    pw.Font boldFont;
    var useAsciiFallback = false;

    try {
      baseFont = await PdfGoogleFonts.notoSansRegular()
          .timeout(const Duration(seconds: 5));
      boldFont = await PdfGoogleFonts.notoSansBold()
          .timeout(const Duration(seconds: 5));
    } catch (_) {
      baseFont = pw.Font.helvetica();
      boldFont = pw.Font.helveticaBold();
      useAsciiFallback = true;
    }

    String text(String value) =>
        useAsciiFallback ? _asciiFallback(value) : value;

    final palette = _triagePalette(result.triageCode);
    final shortId = _shortReportId(result.id);
    final buildingLabel = (result.buildingLabel != null &&
            result.buildingLabel!.trim().isNotEmpty)
        ? result.buildingLabel!.trim()
        : 'Belirtilmedi';

    pw.MemoryImage? photoImage;
    final imagePath = result.imagePath;
    if (imagePath != null &&
        imagePath.isNotEmpty &&
        File(imagePath).existsSync()) {
      try {
        photoImage = pw.MemoryImage(File(imagePath).readAsBytesSync());
      } catch (_) {
        photoImage = null;
      }
    }

    final survey = result.surveySummary;
    final surveyRows = [
      ('Kapı veya pencereler sıkışmış mı?', survey.doorJammed),
      ('Demir donatı (inşaat demiri) görünüyor mu?', survey.rebarVisible),
      ('Duvarda çapraz (X şeklinde) çatlak var mı?', survey.xCracks),
      ('Binada gözle görülür eğilme var mı?', survey.buildingTilted),
    ];

    final doc = pw.Document();
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        theme: pw.ThemeData.withFont(
          base: baseFont,
          bold: boldFont,
        ),
        build: (context) => [
          pw.Container(
            padding: const pw.EdgeInsets.all(16),
            decoration: pw.BoxDecoration(
              color: palette.banner,
              borderRadius: pw.BorderRadius.circular(10),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text(
                      text('CrisisTriage-AI — Yapısal Hasar Raporu'),
                      style: pw.TextStyle(
                        color: PdfColors.white,
                        fontSize: 11,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    pw.Text(
                      '#TRJ-$shortId',
                      style: pw.TextStyle(
                        color: PdfColors.white,
                        fontSize: 11,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                pw.SizedBox(height: 8),
                pw.Text(
                  text(palette.title),
                  style: pw.TextStyle(
                    color: PdfColors.white,
                    fontSize: 20,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.SizedBox(height: 4),
                pw.Text(
                  text(palette.subtitle),
                  style: const pw.TextStyle(
                    color: PdfColors.white,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 14),
          pw.Container(
            padding: const pw.EdgeInsets.all(12),
            decoration: pw.BoxDecoration(
              color: PdfColor.fromHex('#F8FAFC'),
              borderRadius: pw.BorderRadius.circular(8),
              border: pw.Border.all(color: PdfColor.fromHex('#CBD5E1')),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                _metaLine(text('Tarih:'), text(_formatDate(result.createdAt))),
                pw.SizedBox(height: 4),
                _metaLine(text('Bina / Konum:'), text(buildingLabel)),
                if (result.hasLocation) ...[
                  pw.SizedBox(height: 4),
                  _metaLine(
                    text('GPS Koordinatları:'),
                    '${result.latitude!.toStringAsFixed(6)}, ${result.longitude!.toStringAsFixed(6)}',
                  ),
                  pw.SizedBox(height: 4),
                  _metaLine(
                    text('Harita Bağlantısı:'),
                    result.googleMapsUrl ?? '',
                  ),
                ],
              ],
            ),
          ),
          if (photoImage != null) ...[
            pw.SizedBox(height: 14),
            pw.Text(
              text('İncelenen Kolon / Duvar Fotoğrafı'),
              style: pw.TextStyle(
                fontSize: 13,
                fontWeight: pw.FontWeight.bold,
                color: PdfColor.fromHex('#0F172A'),
              ),
            ),
            pw.SizedBox(height: 6),
            pw.Container(
              height: 200,
              width: double.infinity,
              decoration: pw.BoxDecoration(
                color: PdfColor.fromHex('#0F172A'),
                borderRadius: pw.BorderRadius.circular(8),
              ),
              child: pw.Center(
                child: pw.Image(photoImage, fit: pw.BoxFit.contain),
              ),
            ),
          ],
          pw.SizedBox(height: 14),
          pw.Text(
            text('Yapay Zekâ (YOLOv8) Tespitleri'),
            style: pw.TextStyle(
              fontSize: 13,
              fontWeight: pw.FontWeight.bold,
              color: PdfColor.fromHex('#0F172A'),
            ),
          ),
          pw.SizedBox(height: 6),
          if (result.aiDetections.isEmpty)
            pw.Text(
              text('Fotoğrafta belirgin yapısal çatlak tespit edilmedi.'),
              style: pw.TextStyle(
                fontSize: 11,
                color: PdfColor.fromHex('#475569'),
              ),
            )
          else
            pw.TableHelper.fromTextArray(
              headers: [text('Hasar Türü'), text('Güven Oranı')],
              data: result.aiDetections
                  .map((d) => [text(d.damageType), '%${d.confidencePercent}'])
                  .toList(),
              headerStyle: pw.TextStyle(
                fontWeight: pw.FontWeight.bold,
                fontSize: 11,
                color: PdfColors.white,
              ),
              headerDecoration: pw.BoxDecoration(
                color: PdfColor.fromHex('#0F172A'),
              ),
              cellStyle: const pw.TextStyle(fontSize: 11),
              cellPadding: const pw.EdgeInsets.symmetric(
                horizontal: 8,
                vertical: 6,
              ),
              border: pw.TableBorder.all(color: PdfColor.fromHex('#CBD5E1')),
            ),
          pw.SizedBox(height: 14),
          pw.Text(
            text('Hızlı Yapısal Hasar Anketi'),
            style: pw.TextStyle(
              fontSize: 13,
              fontWeight: pw.FontWeight.bold,
              color: PdfColor.fromHex('#0F172A'),
            ),
          ),
          pw.SizedBox(height: 6),
          pw.TableHelper.fromTextArray(
            headers: [text('Anket Sorusu'), text('Yanıt')],
            data: surveyRows
                .map((row) => [text(row.$1), text(row.$2 ? 'Evet' : 'Hayır')])
                .toList(),
            headerStyle: pw.TextStyle(
              fontWeight: pw.FontWeight.bold,
              fontSize: 11,
              color: PdfColors.white,
            ),
            headerDecoration: pw.BoxDecoration(
              color: PdfColor.fromHex('#0F172A'),
            ),
            cellStyle: const pw.TextStyle(fontSize: 11),
            cellPadding: const pw.EdgeInsets.symmetric(
              horizontal: 8,
              vertical: 6,
            ),
            border: pw.TableBorder.all(color: PdfColor.fromHex('#CBD5E1')),
          ),
          pw.SizedBox(height: 14),
          pw.Container(
            padding: const pw.EdgeInsets.all(12),
            decoration: pw.BoxDecoration(
              color: palette.softBg,
              borderRadius: pw.BorderRadius.circular(8),
              border: pw.Border.all(color: palette.banner),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  text('Güvenlik Tavsiyesi'),
                  style: pw.TextStyle(
                    fontSize: 12,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColor.fromHex('#0F172A'),
                  ),
                ),
                pw.SizedBox(height: 4),
                pw.Text(
                  text(result.recommendation),
                  style: const pw.TextStyle(fontSize: 11),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    final tempDir = await getTemporaryDirectory();
    final outputFile = File('${tempDir.path}/CrisisTriage_TRJ_$shortId.pdf');
    await outputFile.writeAsBytes(await doc.save());
    return outputFile;
  }

  pw.Widget _metaLine(String label, String value) {
    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.SizedBox(
          width: 125,
          child: pw.Text(
            label,
            style: pw.TextStyle(
              fontSize: 11,
              fontWeight: pw.FontWeight.bold,
              color: PdfColor.fromHex('#0F172A'),
            ),
          ),
        ),
        pw.Expanded(
          child: pw.Text(
            value,
            style: pw.TextStyle(
              fontSize: 11,
              color: PdfColor.fromHex('#283044'),
            ),
          ),
        ),
      ],
    );
  }
}
