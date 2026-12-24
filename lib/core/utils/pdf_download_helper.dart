import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class PdfSaveResult {
  final String fileName;
  final String displayPath;
  final String? contentUri;
  final bool opened;

  const PdfSaveResult({
    required this.fileName,
    required this.displayPath,
    this.contentUri,
    required this.opened,
  });
}

class PdfDownloadHelper {
  static const MethodChannel _channel =
      MethodChannel('com.gadaiintira.app/pdf_downloader');

  static Future<PdfSaveResult> saveAndOpenPdf({
    required String fileName,
    required Uint8List bytes,
  }) async {
    if (!kIsWeb && Platform.isAndroid) {
      final result = await _channel.invokeMapMethod<String, dynamic>('savePdf', {
        'fileName': fileName,
        'bytes': bytes,
      });

      final uri = result?['uri']?.toString();
      final displayPath =
          result?['displayPath']?.toString() ?? 'Download/$fileName';

      bool opened = false;
      if (uri != null && uri.isNotEmpty) {
        opened = await openSavedPdf(uri);
      }

      return PdfSaveResult(
        fileName: fileName,
        displayPath: displayPath,
        contentUri: uri,
        opened: opened,
      );
    }

    final file = File('${Directory.systemTemp.path}${Platform.pathSeparator}$fileName');
    await file.writeAsBytes(bytes, flush: true);

    return PdfSaveResult(
      fileName: fileName,
      displayPath: file.path,
      opened: false,
    );
  }

  static Future<bool> openSavedPdf(String uri) async {
    if (kIsWeb || !Platform.isAndroid) return false;
    try {
      final opened = await _channel.invokeMethod<bool>('openPdf', {'uri': uri});
      return opened == true;
    } catch (_) {
      return false;
    }
  }
}
