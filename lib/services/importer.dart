import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:pdfrx/pdfrx.dart';

class PickedScript {
  final String name;
  final String ext;
  final Uint8List bytes;
  PickedScript(this.name, this.ext, this.bytes);
  bool get needsPro => ext == 'pdf' || ext == 'docx';
  String get title => name.replaceAll(RegExp(r'\.[^.]+$'), '');
}

class Importer {
  /// Lets the user pick a file; returns null if cancelled.
  static Future<PickedScript?> pick() async {
    final r = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['txt', 'md', 'pdf', 'docx'],
      withData: true,
    );
    if (r == null || r.files.isEmpty) return null;
    final f = r.files.first;
    Uint8List? bytes = f.bytes;
    if (bytes == null && f.path != null) bytes = await File(f.path!).readAsBytes();
    if (bytes == null) throw 'Could not read the file.';
    return PickedScript(f.name, (f.extension ?? '').toLowerCase(), bytes);
  }

  static Future<String> extract(PickedScript p) async {
    switch (p.ext) {
      case 'pdf':
        return _pdf(p.bytes);
      case 'docx':
        return _docx(p.bytes);
      default:
        return utf8.decode(p.bytes, allowMalformed: true);
    }
  }

  static Future<String> _pdf(Uint8List bytes) async {
    final doc = await PdfDocument.openData(bytes);
    final sb = StringBuffer();
    try {
      for (final page in doc.pages) {
        final t = await page.loadText();
        final s = (t?.fullText ?? '').trim();
        if (s.isNotEmpty) {
          sb.writeln(s);
          sb.writeln();
        }
      }
    } finally {
      await doc.dispose();
    }
    final out = sb.toString().trim();
    if (out.isEmpty) {
      throw 'No selectable text found. This looks like a scanned PDF (needs OCR).';
    }
    return out;
  }

  static String _docx(Uint8List bytes) {
    final arc = ZipDecoder().decodeBytes(bytes);
    final file = arc.findFile('word/document.xml');
    if (file == null) throw 'Not a valid .docx file.';
    // archive 3.x exposes `content`, 4.x prefers `readBytes()`; dynamic calls work with both.
    final dyn = file as dynamic;
    List<int> data;
    try {
      data = (dyn.readBytes() as List<int>?) ?? <int>[];
      if (data.isEmpty) data = dyn.content as List<int>;
    } catch (_) {
      data = dyn.content as List<int>;
    }
    final xml = utf8.decode(data, allowMalformed: true);
    final out = <String>[];
    for (final para in xml.split('</w:p>')) {
      var t = para
          .replaceAll(RegExp(r'<w:tab\s*/>'), '\t')
          .replaceAll(RegExp(r'<w:br\s*/>'), '\n')
          .replaceAll(RegExp(r'<[^>]+>'), '');
      t = t
          .replaceAll('&lt;', '<')
          .replaceAll('&gt;', '>')
          .replaceAll('&quot;', '"')
          .replaceAll('&apos;', "'")
          .replaceAll('&amp;', '&')
          .trim();
      if (t.isNotEmpty) out.add(t);
    }
    if (out.isEmpty) throw 'The document has no text.';
    return out.join('\n\n');
  }
}
