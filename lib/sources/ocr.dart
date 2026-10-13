import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import 'common.dart';

/// Рядок тексту з картинки та його місце на ній.
class OcrLine {
  final String text;
  final double left, top, right, bottom;
  const OcrLine(this.text, this.left, this.top, this.right, this.bottom);

  double get cx => (left + right) / 2;
  double get width => right - left;
}

/// Розпізнає текст на картинці прямо на телефоні (Google ML Kit, без мережі).
Future<List<OcrLine>> recognizeImage(Uint8List bytes) async {
  final file = File(
      '${Directory.systemTemp.path}/svitlo_ocr_${DateTime.now().microsecondsSinceEpoch}.jpg');
  await file.writeAsBytes(bytes);
  final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
  try {
    final result =
        await recognizer.processImage(InputImage.fromFilePath(file.path));
    return [
      for (final b in result.blocks)
        for (final l in b.lines)
          OcrLine(l.text, l.boundingBox.left, l.boundingBox.top,
              l.boundingBox.right, l.boundingBox.bottom),
    ];
  } finally {
    await recognizer.close();
    if (await file.exists()) await file.delete();
  }
}

final _queueLabel = RegExp(r'^\D{0,2}(\d)\s*[.,]\s*(\d)\D{0,2}$');

/// Картинка-графік у вигляді плиток: «1.1» зверху, під ним інтервали.
/// Кожен інтервал прив'язуємо до найближчої черги над ним у тій самій колонці.
/// Повертає дату графіка (якщо є) і черга → проміжки без світла.
(int?, Map<String, List<Span>>) parseTileSchedule(List<OcrLine> lines) {
  int? day;
  final labels = <(String, OcrLine)>[];
  final times = <OcrLine>[];
  for (final l in lines) {
    final t = l.text.trim();
    day ??=
        RegExp(r'\d{1,2}\.\d{1,2}\.\d{4}').hasMatch(t) ? findKyivDate(t) : null;
    final q = _queueLabel.firstMatch(t);
    if (q != null) {
      labels.add(('GPV${q[1]}.${q[2]}', l));
    } else if (spansInText(t).isNotEmpty) {
      times.add(l);
    }
  }

  final result = {for (final (q, _) in labels) q: <Span>[]};
  for (final t in times) {
    (String, OcrLine)? best;
    var bestDist = double.infinity;
    for (final (q, l) in labels) {
      if (l.top > t.top) continue; // черга має бути вище
      // Та сама колонка: центри поруч (у межах ширини плитки).
      final dx = (l.cx - t.cx).abs();
      if (dx > math.max(t.width, l.width * 3)) continue;
      final d = (t.top - l.bottom) + dx * 2;
      if (d < bestDist) {
        bestDist = d;
        best = (q, l);
      }
    }
    if (best != null) result[best.$1]!.addAll(spansInText(t.text));
  }
  for (final spans in result.values) {
    spans.sort((a, b) => a.from.compareTo(b.from));
  }
  return (day, result);
}
