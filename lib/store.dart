import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class Script {
  String id;
  String title;
  String body;
  int updated;

  Script({required this.id, this.title = '', this.body = '', int? updated})
      : updated = updated ?? DateTime.now().millisecondsSinceEpoch;

  Map<String, dynamic> toJson() =>
      {'id': id, 'title': title, 'body': body, 'updated': updated};

  factory Script.fromJson(Map<String, dynamic> j) => Script(
        id: j['id'] as String,
        title: (j['title'] ?? '') as String,
        body: (j['body'] ?? '') as String,
        updated: j['updated'] as int?,
      );

  int get wordCount =>
      body.trim().isEmpty ? 0 : body.trim().split(RegExp(r'\s+')).length;
}

class Prefs {
  double fontSize = 40;
  double speed = 60; // pixels per second
  double bgOpacity = 0.6;
  bool mirror = false;
  bool dyslexia = false;
  bool showCamera = true;
  int textColor = 0xFFFFFFFF;
  int resolution = 1; // 0=720p 1=1080p 2=4K (Pro)
  int countdown = 3;
  bool overlay = false;
  double overlayOpacity = 0.9;
  double lineHeight = 1.4;
  double margin = 24;
  int fontIdx = 0; // 0 default, 1 serif, 2 mono, 3 clear sans
  int bgColor = 0xFF000000;
  bool voiceAck = false; // user has seen the speech-recognition notice

  Prefs();

  Map<String, dynamic> toJson() => {
        'fontSize': fontSize,
        'speed': speed,
        'bgOpacity': bgOpacity,
        'mirror': mirror,
        'dyslexia': dyslexia,
        'showCamera': showCamera,
        'textColor': textColor,
        'resolution': resolution,
        'countdown': countdown,
        'overlayOpacity': overlayOpacity,
        'lineHeight': lineHeight,
        'margin': margin,
        'fontIdx': fontIdx,
        'bgColor': bgColor,
        'voiceAck': voiceAck,
      };

  factory Prefs.fromJson(Map<String, dynamic> j) {
    final p = Prefs();
    p.fontSize = ((j['fontSize'] ?? 40) as num).toDouble();
    p.speed = ((j['speed'] ?? 60) as num).toDouble();
    p.bgOpacity = ((j['bgOpacity'] ?? 0.6) as num).toDouble();
    p.mirror = (j['mirror'] ?? false) as bool;
    p.dyslexia = (j['dyslexia'] ?? false) as bool;
    p.showCamera = (j['showCamera'] ?? true) as bool;
    p.textColor = (j['textColor'] ?? 0xFFFFFFFF) as int;
    p.resolution = (j['resolution'] ?? 1) as int;
    p.countdown = (j['countdown'] ?? 3) as int;
    p.lineHeight = ((j['lineHeight'] ?? 1.4) as num).toDouble();
    p.margin = ((j['margin'] ?? 24) as num).toDouble();
    p.fontIdx = (j['fontIdx'] ?? 0) as int;
    p.bgColor = (j['bgColor'] ?? 0xFF000000) as int;
    p.voiceAck = (j['voiceAck'] ?? false) as bool;
    p.overlayOpacity = ((j['overlayOpacity'] ?? 0.9) as num).toDouble();
    return p;
  }
}

class Store extends ChangeNotifier {
  final SharedPreferences _sp;
  List<Script> scripts;
  Prefs prefs;

  Store._(this._sp, this.scripts, this.prefs);

  static Future<Store> load() async {
    final sp = await SharedPreferences.getInstance();
    var scripts = <Script>[];
    var prefs = Prefs();
    try {
      final raw = sp.getString('scripts');
      if (raw != null) {
        scripts = (jsonDecode(raw) as List)
            .map((e) => Script.fromJson(e as Map<String, dynamic>))
            .toList();
      }
      final pr = sp.getString('prefs');
      if (pr != null) prefs = Prefs.fromJson(jsonDecode(pr));
    } catch (_) {}
    scripts.sort((a, b) => b.updated.compareTo(a.updated));
    return Store._(sp, scripts, prefs);
  }

  Future<void> _persist() => _sp.setString(
      'scripts', jsonEncode(scripts.map((s) => s.toJson()).toList()));

  /// Upsert. A brand-new empty script is not stored.
  void save(Script s) {
    final i = scripts.indexWhere((x) => x.id == s.id);
    final empty = s.title.trim().isEmpty && s.body.trim().isEmpty;
    if (i < 0 && empty) return;
    s.updated = DateTime.now().millisecondsSinceEpoch;
    if (i < 0) {
      scripts.insert(0, s);
    } else {
      scripts[i] = s;
    }
    scripts.sort((a, b) => b.updated.compareTo(a.updated));
    _persist();
    notifyListeners();
  }

  void delete(String id) {
    scripts.removeWhere((s) => s.id == id);
    _persist();
    notifyListeners();
  }

  void savePrefs() {
    _sp.setString('prefs', jsonEncode(prefs.toJson()));
  }
}
