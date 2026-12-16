import 'dart:typed_data';

import 'package:printing/printing.dart';

/// Hands a finished PDF to the user: the share sheet on a phone (to save
/// it, print it or send it to a print shop), a download on the web. A class
/// rather than a direct printing call so tests can hand screens a fake one.
class PdfSharer {
  const PdfSharer();

  Future<void> share(Uint8List pdf, String filename) => Printing.sharePdf(bytes: pdf, filename: filename);
}
