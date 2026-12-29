import 'dart:io';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../models/triage_result.dart';
import 'api_service.dart';

/// Triyaj sonucunu QR kod, tespit kutulu fotoğraflar, 3 seçenekli anket ve
/// AI vs Mühendis karşılaştırması içeren profesyonel Türkçe PDF raporuna dönüştürür.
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

  /// QR kod içinde saklanan standart özet metnini üretir.
  String buildQrPayload(TriageResult result) {
    final shortId = _shortReportId(result.id);
    final parts = [
      'CrisisTriage-AI',
      'ID: #TRJ-$shortId',
      'Bina: ${result.displayTitle}',
      'AI: ${result.resolvedAiTriageCode}',
      if (result.finalTriageCode != null) 'Muhendis: ${result.finalTriageCode}',
      'Durum: ${result.workflowStatus}',
      if (result.googleMapsUrl != null) 'Harita: ${result.googleMapsUrl}',
    ];
    return parts.join('\n');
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
          softBg: PdfColor.fromHex('#FEF3C7'),
          title: 'TRİYAJ KODU: SARI',
          subtitle: 'Orta Risk — Yetkili Mühendis Onayı Beklenmeli',
        );
      case 'GREEN':
      default:
        return (
          banner: PdfColor.fromHex('#16A34A'),
          softBg: PdfColor.fromHex('#DCFCE7'),
          title: 'TRİYAJ KODU: YEŞİL',
          subtitle: 'Düşük Risk — Ön Değerlendirme Güvenli',
        );
    }
  }

  Future<Uint8List?> _loadPhotoBytes(ReportPhoto photo) async {
    final localPath = photo.localPath;
    if (localPath != null &&
        localPath.isNotEmpty &&
        File(localPath).existsSync()) {
      try {
        return await File(localPath).readAsBytes();
      } catch (_) {
        // Uzak URL'ye düş.
      }
    }

    final remoteUrl = photo.photoUrl;
    if (remoteUrl != null && remoteUrl.trim().isNotEmpty) {
      try {
        final resolved = await ApiService().resolvePhotoUrl(remoteUrl);
        if (resolved != null && resolved.isNotEmpty) {
          final response = await http
              .get(Uri.parse(resolved))
              .timeout(const Duration(seconds: 6));
          if (response.statusCode == 200 && response.bodyBytes.isNotEmpty) {
            return response.bodyBytes;
          }
        }
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  PdfColor _boxColorForDamage(String damageType) {
    final lower = damageType.toLowerCase();
    if (lower.contains('major') || lower.contains('severe')) {
      return PdfColor.fromHex('#DC2626');
    }
    if (lower.contains('moderate') || lower.contains('crack')) {
      return PdfColor.fromHex('#D97706');
    }
    return PdfColor.fromHex('#0284C7');
  }

  List<ReportPhoto> _resolveReportPhotos(TriageResult result) {
    if (result.photos.isNotEmpty) return result.photos;
    if (result.imagePath != null && result.imagePath!.isNotEmpty) {
      return [
        ReportPhoto(
          id: '${result.id}-legacy',
          localPath: result.imagePath,
          photoType: 'Bina Fotoğrafı',
          width: result.imageWidth,
          height: result.imageHeight,
          worstSeverity: result.effectiveTriageCode,
          detections: result.aiDetections,
        ),
      ];
    }
    return const [];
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

    final palette = _triagePalette(result.effectiveTriageCode);
    final shortId = _shortReportId(result.id);
    final qrPayload = buildQrPayload(result);

    pw.MemoryImage? brandIconImage;
    try {
      final iconBytes = await rootBundle.load('assets/icon/app_icon.png');
      brandIconImage = pw.MemoryImage(iconBytes.buffer.asUint8List());
    } catch (_) {
      brandIconImage = null;
    }

    final reportPhotos = _resolveReportPhotos(result);
    final renderedPhotos = <pw.Widget>[];

    for (var i = 0; i < reportPhotos.length; i++) {
      final photo = reportPhotos[i];
      final bytes = await _loadPhotoBytes(photo);
      if (bytes == null) continue;

      final image = pw.MemoryImage(bytes);
      final detections = photo.detections.isNotEmpty
          ? photo.detections
          : (reportPhotos.length == 1 ? result.aiDetections : <AiDetection>[]);

      const double containerW = 242;
      const double containerH = 162;

      renderedPhotos.add(
        pw.Container(
          width: containerW,
          margin: const pw.EdgeInsets.only(bottom: 10),
          decoration: pw.BoxDecoration(
            borderRadius: pw.BorderRadius.circular(6),
            border: pw.Border.all(color: PdfColor.fromHex('#CBD5E1')),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              pw.SizedBox(
                width: containerW,
                height: containerH,
                child: pw.Stack(
                  children: [
                    pw.Image(
                      image,
                      width: containerW,
                      height: containerH,
                      fit: pw.BoxFit.fill,
                    ),
                    for (final det in detections)
                      if (det.hasValidBbox)
                        pw.Positioned(
                          left: det.bbox![0].clamp(0.0, 1.0) * containerW,
                          top: det.bbox![1].clamp(0.0, 1.0) * containerH,
                          child: pw.Container(
                            width: ((det.bbox![2] - det.bbox![0]).clamp(0.02, 1.0)) *
                                containerW,
                            height: ((det.bbox![3] - det.bbox![1]).clamp(0.02, 1.0)) *
                                containerH,
                            decoration: pw.BoxDecoration(
                              border: pw.Border.all(
                                color: _boxColorForDamage(det.damageType),
                                width: 1.6,
                              ),
                            ),
                            child: pw.Align(
                              alignment: pw.Alignment.topLeft,
                              child: pw.Container(
                                padding: const pw.EdgeInsets.symmetric(
                                  horizontal: 3,
                                  vertical: 1,
                                ),
                                color: _boxColorForDamage(det.damageType),
                                child: pw.Text(
                                  text(
                                    '${det.damageType} %${det.confidencePercent}',
                                  ),
                                  style: const pw.TextStyle(
                                    color: PdfColors.white,
                                    fontSize: 6.5,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                  ],
                ),
              ),
              pw.Padding(
                padding: const pw.EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 4,
                ),
                child: pw.Text(
                  text(
                    '#${i + 1} • ${photo.photoType}${photo.caption != null && photo.caption!.trim().isNotEmpty ? " — ${photo.caption!.trim()}" : ""}',
                  ),
                  style: pw.TextStyle(
                    fontSize: 8.5,
                    color: PdfColor.fromHex('#334155'),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final survey = result.surveySummary;
    final surveyRows = [
      ('Kapı veya pencereler sıkışmış mı?', survey.resolvedDoorJammed.labelTr),
      (
        'Demir donatı (inşaat demiri) görünüyor mu? (KRİTİK)',
        survey.resolvedRebarVisible.labelTr,
      ),
      ('Duvarda çapraz (X şeklinde) çatlak var mı?', survey.resolvedXCracks.labelTr),
      (
        'Binada gözle görülür eğilme var mı? (KRİTİK)',
        survey.resolvedBuildingTilted.labelTr,
      ),
    ];

    final doc = pw.Document();
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(26),
        theme: pw.ThemeData.withFont(
          base: baseFont,
          bold: boldFont,
        ),
        build: (context) => [
          pw.Container(
            padding: const pw.EdgeInsets.all(14),
            decoration: pw.BoxDecoration(
              color: palette.banner,
              borderRadius: pw.BorderRadius.circular(10),
            ),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
                if (brandIconImage != null) ...[
                  pw.ClipRRect(
                    horizontalRadius: 8,
                    verticalRadius: 8,
                    child: pw.Image(
                      brandIconImage,
                      width: 44,
                      height: 44,
                      fit: pw.BoxFit.cover,
                    ),
                  ),
                  pw.SizedBox(width: 10),
                ],
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        text('CrisisTriage-AI — Yapısal Hasar Raporu (#TRJ-$shortId)'),
                        style: pw.TextStyle(
                          color: PdfColors.white,
                          fontSize: 10.5,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                      pw.SizedBox(height: 6),
                      pw.Text(
                        text(palette.title),
                        style: pw.TextStyle(
                          color: PdfColors.white,
                          fontSize: 19,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                      pw.SizedBox(height: 3),
                      pw.Text(
                        text(palette.subtitle),
                        style: const pw.TextStyle(
                          color: PdfColors.white,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                pw.SizedBox(width: 10),
                pw.Container(
                  padding: const pw.EdgeInsets.all(4),
                  decoration: pw.BoxDecoration(
                    color: PdfColors.white,
                    borderRadius: pw.BorderRadius.circular(6),
                  ),
                  child: pw.BarcodeWidget(
                    barcode: pw.Barcode.qrCode(),
                    data: qrPayload,
                    width: 62,
                    height: 62,
                  ),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 12),
          pw.Container(
            padding: const pw.EdgeInsets.all(11),
            decoration: pw.BoxDecoration(
              color: PdfColor.fromHex('#F8FAFC'),
              borderRadius: pw.BorderRadius.circular(8),
              border: pw.Border.all(color: PdfColor.fromHex('#CBD5E1')),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                _metaLine(text('Tarih:'), text(_formatDate(result.createdAt))),
                pw.SizedBox(height: 3),
                _metaLine(text('Bina / Konum:'), text(result.displayTitle)),
                pw.SizedBox(height: 3),
                _metaLine(text('İş Akışı Durumu:'), text(result.workflowLabelTr)),
                if (result.floorCount != null) ...[
                  pw.SizedBox(height: 3),
                  _metaLine(text('Kat Sayısı:'), '${result.floorCount}'),
                ],
                if (result.uavtCode != null &&
                    result.uavtCode!.trim().isNotEmpty) ...[
                  pw.SizedBox(height: 3),
                  _metaLine(
                    text('UAVT Kodu (Manuel):'),
                    text(result.uavtCode!.trim()),
                  ),
                ],
                if (result.citizenName != null &&
                    result.citizenName!.trim().isNotEmpty) ...[
                  pw.SizedBox(height: 3),
                  _metaLine(
                    text('Başvuran Vatandaş:'),
                    text(
                      '${result.citizenName!.trim()}${result.citizenPhone != null && result.citizenPhone!.trim().isNotEmpty ? " (${result.citizenPhone!.trim()})" : ""}',
                    ),
                  ),
                ],
                if (result.hasLocation) ...[
                  pw.SizedBox(height: 3),
                  _metaLine(
                    text('GPS Koordinatları:'),
                    '${result.latitude!.toStringAsFixed(6)}, ${result.longitude!.toStringAsFixed(6)}',
                  ),
                ],
              ],
            ),
          ),
          pw.SizedBox(height: 12),
          pw.Container(
            padding: const pw.EdgeInsets.all(11),
            decoration: pw.BoxDecoration(
              color: PdfColor.fromHex('#EFF6FF'),
              borderRadius: pw.BorderRadius.circular(8),
              border: pw.Border.all(color: PdfColor.fromHex('#BFDBFE')),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  text('Yapay Zekâ ve Mühendis Karşılaştırması'),
                  style: pw.TextStyle(
                    fontSize: 12,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColor.fromHex('#1E40AF'),
                  ),
                ),
                pw.SizedBox(height: 4),
                _metaLine(
                  text('AI Ön Değerlendirmesi:'),
                  text(result.resolvedAiTriageCode),
                ),
                pw.SizedBox(height: 3),
                _metaLine(
                  text('Mühendis Nihai Kararı:'),
                  text(result.finalTriageCode ?? 'Henüz onaylanmadı'),
                ),
                if (result.engineerName != null &&
                    result.engineerName!.trim().isNotEmpty) ...[
                  pw.SizedBox(height: 3),
                  _metaLine(
                    text('İnceleyen Mühendis:'),
                    text(
                      '${result.engineerName!.trim()}${result.engineerImoNo != null && result.engineerImoNo!.trim().isNotEmpty ? " • ${result.engineerImoNo!.trim()}" : ""}',
                    ),
                  ),
                ],
                if (result.engineerNote != null &&
                    result.engineerNote!.trim().isNotEmpty) ...[
                  pw.SizedBox(height: 3),
                  _metaLine(
                    text('Mühendis Teknik Notu:'),
                    text(result.engineerNote!.trim()),
                  ),
                ],
                if (result.engineerSignatureMock != null &&
                    result.engineerSignatureMock!.trim().isNotEmpty) ...[
                  pw.SizedBox(height: 3),
                  _metaLine(
                    text('E-İmza (Simülasyon):'),
                    text(result.engineerSignatureMock!.trim()),
                  ),
                ],
                if (result.fieldNote != null &&
                    result.fieldNote!.trim().isNotEmpty) ...[
                  pw.SizedBox(height: 3),
                  _metaLine(
                    text('AFAD Saha Notu:'),
                    text(result.fieldNote!.trim()),
                  ),
                ],
              ],
            ),
          ),
          if (renderedPhotos.isNotEmpty) ...[
            pw.SizedBox(height: 12),
            pw.Text(
              text('İncelenen Fotoğraflar ve YOLOv8 Tespit Kutuları'),
              style: pw.TextStyle(
                fontSize: 12.5,
                fontWeight: pw.FontWeight.bold,
                color: PdfColor.fromHex('#1E293B'),
              ),
            ),
            pw.SizedBox(height: 6),
            pw.Wrap(
              spacing: 12,
              runSpacing: 6,
              children: renderedPhotos,
            ),
          ],
          pw.SizedBox(height: 12),
          pw.Text(
            text('Yapay Zekâ (YOLOv8) Tespit Özeti'),
            style: pw.TextStyle(
              fontSize: 12.5,
              fontWeight: pw.FontWeight.bold,
              color: PdfColor.fromHex('#1E293B'),
            ),
          ),
          pw.SizedBox(height: 5),
          if (result.aiDetections.isEmpty)
            pw.Text(
              text('Fotoğraflarda belirgin yapısal çatlak tespit edilmedi.'),
              style: pw.TextStyle(
                fontSize: 10.5,
                color: PdfColor.fromHex('#64748B'),
              ),
            )
          else
            pw.TableHelper.fromTextArray(
              headers: [text('Fotoğraf'), text('Hasar Türü'), text('Güven')],
              data: result.aiDetections
                  .map(
                    (d) => [
                      d.photoIndex != null ? '#${d.photoIndex! + 1}' : '#1',
                      text(d.damageType),
                      '%${d.confidencePercent}',
                    ],
                  )
                  .toList(),
              headerStyle: pw.TextStyle(
                fontWeight: pw.FontWeight.bold,
                fontSize: 10,
                color: PdfColors.white,
              ),
              headerDecoration: pw.BoxDecoration(
                color: PdfColor.fromHex('#1E293B'),
              ),
              cellStyle: const pw.TextStyle(fontSize: 10),
              cellPadding: const pw.EdgeInsets.symmetric(
                horizontal: 8,
                vertical: 5,
              ),
              border: pw.TableBorder.all(color: PdfColor.fromHex('#CBD5E1')),
            ),
          pw.SizedBox(height: 12),
          pw.Text(
            text('3 Seçenekli Akıllı Hasar Anketi'),
            style: pw.TextStyle(
              fontSize: 12.5,
              fontWeight: pw.FontWeight.bold,
              color: PdfColor.fromHex('#1E293B'),
            ),
          ),
          pw.SizedBox(height: 5),
          pw.TableHelper.fromTextArray(
            headers: [text('Anket Sorusu'), text('Yanıt')],
            data: surveyRows
                .map((row) => [text(row.$1), text(row.$2)])
                .toList(),
            headerStyle: pw.TextStyle(
              fontWeight: pw.FontWeight.bold,
              fontSize: 10,
              color: PdfColors.white,
            ),
            headerDecoration: pw.BoxDecoration(
              color: PdfColor.fromHex('#1E293B'),
            ),
            cellStyle: const pw.TextStyle(fontSize: 10),
            cellPadding: const pw.EdgeInsets.symmetric(
              horizontal: 8,
              vertical: 5,
            ),
            border: pw.TableBorder.all(color: PdfColor.fromHex('#CBD5E1')),
          ),
          if (survey.unsureCount >= 2) ...[
            pw.SizedBox(height: 4),
            pw.Text(
              text(
                'Not: ${survey.unsureCount} adet "Emin Değilim" yanıtı nedeniyle tedbirli triyaj uygulanmıştır.',
              ),
              style: pw.TextStyle(
                fontSize: 9.5,
                color: PdfColor.fromHex('#92400E'),
              ),
            ),
          ],
          pw.SizedBox(height: 12),
          pw.Container(
            padding: const pw.EdgeInsets.all(10),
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
                    fontSize: 11,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColor.fromHex('#1E293B'),
                  ),
                ),
                pw.SizedBox(height: 3),
                pw.Text(
                  text(result.recommendation),
                  style: const pw.TextStyle(fontSize: 10),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 10),
          pw.Container(
            padding: const pw.EdgeInsets.all(8),
            decoration: pw.BoxDecoration(
              color: PdfColor.fromHex('#F1F5F9'),
              borderRadius: pw.BorderRadius.circular(6),
            ),
            child: pw.Text(
              text(
                'Yasal Uyarı: Bu belge yapay zekâ ve kullanıcı beyanına dayalı ön değerlendirme amaçlıdır; resmi yapısal güvenlik raporu yerine geçmez. E-İmza alanı mezuniyet projesi kapsamında simülasyondur (Mock).',
              ),
              style: pw.TextStyle(
                fontSize: 8.5,
                color: PdfColor.fromHex('#64748B'),
              ),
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
          width: 138,
          child: pw.Text(
            label,
            style: pw.TextStyle(
              fontSize: 10,
              fontWeight: pw.FontWeight.bold,
              color: PdfColor.fromHex('#1E293B'),
            ),
          ),
        ),
        pw.Expanded(
          child: pw.Text(
            value,
            style: pw.TextStyle(
              fontSize: 10,
              color: PdfColor.fromHex('#283044'),
            ),
          ),
        ),
      ],
    );
  }
}
