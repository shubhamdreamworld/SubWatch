/// A payment screenshot to text, on the phone (Google ML Kit, offline):
/// nothing is uploaded. Then [parseReceipt] makes a suggestion of it.
library;

import 'package:flutter/foundation.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import 'receipt_parser.dart';

class ReceiptReader {
  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// The suggestion from the image at [path]; an empty guess when nothing
  /// could be read.
  static Future<ReceiptGuess> read(String path) async {
    if (!supported) return const ReceiptGuess();
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final result = await recognizer.processImage(
        InputImage.fromFilePath(path),
      );
      return parseReceipt(result.text);
    } finally {
      await recognizer.close();
    }
  }
}
