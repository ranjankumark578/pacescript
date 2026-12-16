/// Builds an .srt caption file for a recording.
/// [samples] = list of [elapsedMs, scrollFraction 0..1] logged while recording.
/// Caption timing follows where the text actually was while you recorded,
/// so it matches your real reading pace (approximate, line-length based).
String buildSrt(String script, List<List<num>> samples, int totalMs) {
  final clean = script.replaceAll(RegExp(r'\[\[.*?\]\]', dotAll: true), '');
  final sentences = RegExp(r'[^.!?\n]+[.!?]*')
      .allMatches(clean)
      .map((m) => m.group(0)!.trim())
      .where((s) => s.isNotEmpty)
      .toList();
  if (sentences.isEmpty || samples.isEmpty) return '';

  final totalChars = sentences.fold<int>(0, (a, s) => a + s.length);
  final startFrac = <double>[];
  var acc = 0;
  for (final s in sentences) {
    startFrac.add(acc / totalChars);
    acc += s.length;
  }

  int timeFor(double f) {
    if (f <= 0) return 0;
    for (final s in samples) {
      if (s[1] >= f) return s[0].toInt();
    }
    return totalMs;
  }

  final starts = <int>[];
  for (final f in startFrac) {
    var t = timeFor(f);
    if (starts.isNotEmpty && t < starts.last) t = starts.last;
    starts.add(t);
  }

  String fmt(int ms) {
    final h = ms ~/ 3600000;
    final m = (ms % 3600000) ~/ 60000;
    final s = (ms % 60000) ~/ 1000;
    final x = ms % 1000;
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(h)}:${two(m)}:${two(s)},${x.toString().padLeft(3, '0')}';
  }

  final sb = StringBuffer();
  for (var i = 0; i < sentences.length; i++) {
    var end = i + 1 < sentences.length ? starts[i + 1] : totalMs;
    if (end <= starts[i]) end = starts[i] + 1200;
    sb.writeln(i + 1);
    sb.writeln('${fmt(starts[i])} --> ${fmt(end)}');
    sb.writeln(sentences[i]);
    sb.writeln();
  }
  return sb.toString();
}
