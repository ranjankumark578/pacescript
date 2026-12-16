import 'dart:async';
import 'dart:io';
import 'package:camera/camera.dart';
import 'package:floating/floating.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:gal/gal.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:window_manager/window_manager.dart';
import '../app_info.dart';
import '../services/desktop.dart';
import '../services/pro.dart';
import '../services/remote_server.dart';
import '../services/srt.dart';
import '../store.dart';

final RegExp _cue = RegExp(r'\[\[(.*?)\]\]', dotAll: true);

class PrompterScreen extends StatefulWidget {
  final Store store;
  final Script script;
  const PrompterScreen({super.key, required this.store, required this.script});

  @override
  State<PrompterScreen> createState() => _PrompterScreenState();
}

class _PrompterScreenState extends State<PrompterScreen>
    with SingleTickerProviderStateMixin {
  final ScrollController _sc = ScrollController();
  late final Ticker _ticker;
  Duration _last = Duration.zero;

  bool playing = false;
  bool showUi = true;
  bool voiceOn = false;
  bool recording = false;
  int? countdown;
  int _cdToken = 0;

  // camera
  CameraController? cam;
  List<CameraDescription> _cams = [];
  int _camIdx = 0;
  bool _camBusy = false;
  static const _presets = [
    ResolutionPreset.high, // 720p
    ResolutionPreset.veryHigh, // 1080p
    ResolutionPreset.ultraHigh, // 4K where supported
  ];

  // recording + captions
  final Stopwatch _recWatch = Stopwatch();
  Timer? _recTimer;
  final List<List<num>> _samples = [];
  String _lastSrt = '';

  // voice
  final SpeechToText _stt = SpeechToText();
  late final List<String> words;
  int wordIdx = 0;

  // remote + desktop
  RemoteServer? _remote;

  // Picture-in-Picture (Android)
  final Floating _floating = Floating();
  StreamSubscription<PiPStatus>? _pipSub;
  bool inPip = false;
  DesktopHotkeys? _hot;

  Prefs get p => widget.store.prefs;

  static String _norm(String s) => s
      .toLowerCase()
      .replaceAll(RegExp(r"[^\p{L}\p{N}\s']", unicode: true), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  @override
  void initState() {
    super.initState();
    words = _norm(widget.script.body.replaceAll(_cue, ' '))
        .split(' ')
        .where((w) => w.isNotEmpty)
        .toList();
    _ticker = createTicker(_tick)..start();
    WakelockPlus.enable();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    _initCam();
    if (Platform.isAndroid) {
      _pipSub = _floating.pipStatusStream.listen((s) {
        if (mounted) {
          setState(() {
            inPip = s == PiPStatus.enabled;
            if (!inPip) showUi = true;
          });
        }
      });
    }
    if (Platform.isWindows && ProService.I.isPro) {
      _hot = DesktopHotkeys()
        ..register({
          PhysicalKeyboardKey.space: _togglePlay,
          PhysicalKeyboardKey.arrowUp: () => _speed(10),
          PhysicalKeyboardKey.arrowDown: () => _speed(-10),
          PhysicalKeyboardKey.home: _restart,
          PhysicalKeyboardKey.equal: () => _font(4),
          PhysicalKeyboardKey.minus: () => _font(-4),
        });
    }
  }

  @override
  void dispose() {
    voiceOn = false;
    _cdToken++;
    _stt.cancel();
    _recTimer?.cancel();
    cam?.dispose();
    _remote?.stop();
    _pipSub?.cancel();
    _hot?.dispose();
    if (Platform.isWindows && p.overlay) {
      p.overlay = false;
      windowManager.setAlwaysOnTop(false);
      windowManager.setOpacity(1.0);
    }
    _ticker.dispose();
    _sc.dispose();
    WakelockPlus.disable();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    widget.store.savePrefs();
    super.dispose();
  }

  void _msg(String m, {SnackBarAction? action}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(m),
      action: action,
      duration: Duration(seconds: action == null ? 4 : 12),
    ));
  }

  // ---------- scrolling ----------
  void _tick(Duration d) {
    final dt = (d - _last).inMicroseconds / 1e6;
    _last = d;
    if (!playing || voiceOn || !_sc.hasClients) return;
    final max = _sc.position.maxScrollExtent;
    final next = _sc.offset + p.speed * dt;
    if (next >= max) {
      _sc.jumpTo(max);
      setState(() => playing = false);
    } else {
      _sc.jumpTo(next);
    }
  }

  Future<void> _beginWithCountdown() async {
    final token = ++_cdToken;
    for (int i = p.countdown; i > 0; i--) {
      if (!mounted || token != _cdToken) return;
      setState(() => countdown = i);
      await Future.delayed(const Duration(seconds: 1));
    }
    if (!mounted || token != _cdToken) return;
    setState(() {
      countdown = null;
      if (!voiceOn) playing = true;
    });
  }

  void _togglePlay() {
    if (countdown != null) {
      _cdToken++;
      setState(() => countdown = null);
      return;
    }
    if (playing) {
      setState(() => playing = false);
      return;
    }
    if (_sc.hasClients && _sc.offset >= _sc.position.maxScrollExtent - 1) {
      _sc.jumpTo(0);
      wordIdx = 0;
    }
    if (!_sc.hasClients || _sc.offset < 2) {
      _beginWithCountdown();
    } else {
      setState(() {
        if (!voiceOn) playing = true;
      });
    }
  }

  void _restart() {
    _cdToken++;
    if (_sc.hasClients) _sc.jumpTo(0);
    wordIdx = 0;
    setState(() {
      playing = false;
      countdown = null;
    });
  }

  void _speed(double delta) =>
      setState(() => p.speed = (p.speed + delta).clamp(10, 300));

  void _font(double delta) =>
      setState(() => p.fontSize = (p.fontSize + delta).clamp(16, 120));

  void _page(int dir) {
    if (!_sc.hasClients) return;
    final h = MediaQuery.of(context).size.height * 0.6;
    final t = (_sc.offset + dir * h).clamp(0.0, _sc.position.maxScrollExtent);
    _sc.animateTo(t,
        duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
  }

  // ---------- voice follow ----------
  Future<void> _toggleVoice() async {
    if (voiceOn) {
      voiceOn = false;
      await _stt.stop();
      if (mounted) setState(() {});
      return;
    }
    if (!p.voiceAck) {
      final agreed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Voice-follow'),
          content: const Text(kVoiceNotice),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Continue')),
          ],
        ),
      );
      if (agreed != true) return;
      p.voiceAck = true;
      widget.store.savePrefs();
    }
    final ok = await _stt.initialize(
      onError: (_) {},
      onStatus: (s) {
        if ((s == 'done' || s == 'notListening') && voiceOn && mounted) {
          Future.delayed(const Duration(milliseconds: 400), _listen);
        }
      },
    );
    if (!ok) {
      _msg('Speech recognition is not available on this device.');
      return;
    }
    setState(() {
      voiceOn = true;
      playing = false;
    });
    _listen();
  }

  void _listen() {
    if (!voiceOn || _stt.isListening) return;
    _stt.listen(
      onResult: (r) => _match(r.recognizedWords),
      listenFor: const Duration(minutes: 5),
      pauseFor: const Duration(seconds: 30),
      listenOptions: SpeechListenOptions(
        partialResults: true,
        listenMode: ListenMode.dictation,
      ),
    );
  }

  void _match(String heard) {
    if (words.isEmpty) return;
    final h = _norm(heard).split(' ').where((w) => w.isNotEmpty).toList();
    if (h.length < 2) return;
    final tail = h.sublist(h.length > 3 ? h.length - 3 : 0);
    final start = (wordIdx - 8).clamp(0, words.length);
    final end = (wordIdx + 60).clamp(0, words.length);
    for (int i = start; i + tail.length <= end; i++) {
      var ok = true;
      for (int k = 0; k < tail.length; k++) {
        if (words[i + k] != tail[k]) {
          ok = false;
          break;
        }
      }
      if (ok) {
        wordIdx = i + tail.length;
        _scrollToWord();
        return;
      }
    }
  }

  void _scrollToWord() {
    if (!_sc.hasClients || words.isEmpty) return;
    final max = _sc.position.maxScrollExtent;
    final t = (wordIdx / words.length * max).clamp(0.0, max);
    _sc.animateTo(t,
        duration: const Duration(milliseconds: 350), curve: Curves.easeOut);
  }

  // ---------- camera / recording ----------
  Future<void> _initCam() async {
    if (!p.showCamera || _camBusy) return;
    _camBusy = true;
    try {
      if (_cams.isEmpty) {
        _cams = await availableCameras();
        final fi =
            _cams.indexWhere((c) => c.lensDirection == CameraLensDirection.front);
        _camIdx = fi < 0 ? 0 : fi;
      }
      if (_cams.isEmpty) {
        _msg('No camera found.');
        return;
      }
      final old = cam;
      if (mounted) setState(() => cam = null);
      await old?.dispose();
      var res = p.resolution;
      if (res == 2 && !ProService.I.isPro) res = 1;
      final ctl =
          CameraController(_cams[_camIdx], _presets[res], enableAudio: true);
      await ctl.initialize();
      if (!mounted) {
        ctl.dispose();
        return;
      }
      setState(() => cam = ctl);
    } catch (e) {
      _msg('Camera unavailable: $e');
    } finally {
      _camBusy = false;
    }
  }

  Future<void> _disposeCam() async {
    if (recording) return;
    final c = cam;
    if (mounted) setState(() => cam = null);
    await c?.dispose();
  }

  void _switchCamera() {
    if (recording || _cams.length < 2) return;
    _camIdx = (_camIdx + 1) % _cams.length;
    _initCam();
  }

  Future<void> _toggleRec() async {
    final c = cam;
    if (c == null || !c.value.isInitialized) {
      _msg('Turn the camera on in settings first.');
      return;
    }
    try {
      if (!recording) {
        await c.startVideoRecording();
        _samples.clear();
        _recWatch
          ..reset()
          ..start();
        _recTimer = Timer.periodic(const Duration(milliseconds: 200), (_) {
          if (!_sc.hasClients) return;
          final m = _sc.position.maxScrollExtent;
          _samples.add([
            _recWatch.elapsedMilliseconds,
            m <= 0 ? 0.0 : (_sc.offset / m).clamp(0.0, 1.0)
          ]);
        });
        setState(() => recording = true);
        _beginWithCountdown();
      } else {
        _recTimer?.cancel();
        _recWatch.stop();
        _cdToken++;
        final f = await c.stopVideoRecording();
        setState(() {
          recording = false;
          playing = false;
          countdown = null;
        });
        await _saveVideo(f);
      }
    } catch (e) {
      _msg('Recording error: $e');
    }
  }

  Future<void> _saveVideo(XFile f) async {
    String where;
    try {
      if (Platform.isAndroid || Platform.isIOS) {
        await Gal.putVideo(f.path);
        where = 'Video saved to gallery.';
      } else {
        final dir = await getApplicationDocumentsDirectory();
        final dest =
            '${dir.path}${Platform.pathSeparator}${kAppSlug}_${DateTime.now().millisecondsSinceEpoch}.mp4';
        await File(f.path).copy(dest);
        where = 'Saved: $dest';
      }
    } catch (e) {
      _msg('Could not save video: $e');
      return;
    }
    _lastSrt = buildSrt(widget.script.body, _samples, _recWatch.elapsedMilliseconds);
    _msg(where,
        action: _lastSrt.isEmpty
            ? null
            : SnackBarAction(label: 'Captions (.srt)', onPressed: _exportSrt));
  }

  Future<void> _exportSrt() async {
    if (!await Paywall.require(context, 'Caption export')) return;
    try {
      final mobile = Platform.isAndroid || Platform.isIOS;
      final dir = mobile
          ? await getTemporaryDirectory()
          : await getApplicationDocumentsDirectory();
      final path =
          '${dir.path}${Platform.pathSeparator}${kAppSlug}_${DateTime.now().millisecondsSinceEpoch}.srt';
      await File(path).writeAsString(_lastSrt);
      if (mobile) {
        await Share.shareXFiles([XFile(path)], text: 'Captions (.srt)');
      } else {
        _msg('Captions saved: $path');
      }
    } catch (e) {
      _msg('Could not export captions: $e');
    }
  }

  // ---------- remote ----------
  void _remoteCmd(String c) {
    if (!mounted) return;
    switch (c) {
      case 'play':
        _togglePlay();
        break;
      case 'restart':
        _restart();
        break;
      case 'faster':
        _speed(10);
        break;
      case 'slower':
        _speed(-10);
        break;
      case 'bigger':
        _font(4);
        break;
      case 'smaller':
        _font(-4);
        break;
      case 'up':
        _page(-1);
        break;
      case 'down':
        _page(1);
        break;
    }
  }

  Future<void> _toggleRemote() async {
    if (_remote != null) {
      await _remote!.stop();
      if (mounted) setState(() => _remote = null);
      _msg('Remote stopped.');
      return;
    }
    if (!await Paywall.require(context, 'Phone remote')) return;
    final r = RemoteServer(
      onCommand: _remoteCmd,
      status: () => {
        'playing': playing,
        'speed': p.speed.round(),
        'font': p.fontSize.round(),
      },
    );
    final url = await r.start();
    if (url == null) {
      _msg('Could not start remote. Connect to Wi-Fi and try again.');
      return;
    }
    if (!mounted) return;
    setState(() => _remote = r);
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Phone remote'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('On another device on the same Wi-Fi, open this address in a browser:'),
            const SizedBox(height: 12),
            SelectableText(url,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            const Text('Tap the remote icon again to stop.'),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))
        ],
      ),
    );
  }

  // ---------- Picture-in-Picture ----------
  Future<void> _enterPip() async {
    if (!Platform.isAndroid) {
      _msg('Use Overlay mode (Settings) on Windows.');
      return;
    }
    try {
      if (!await _floating.isPipAvailable) {
        _msg('Picture-in-Picture is not available on this device.');
        return;
      }
      setState(() {
        showUi = false;
        if (!voiceOn) playing = true;
      });
      await _floating.enable(ImmediatePiP(aspectRatio: Rational(9, 16)));
    } catch (e) {
      _msg('Could not start Picture-in-Picture: $e');
    }
  }

  // ---------- Windows overlay ----------
  Future<void> _setOverlay(bool on) async {
    if (!Platform.isWindows) return;
    if (on && !await Paywall.require(context, 'Overlay mode')) return;
    p.overlay = on;
    await windowManager.setAlwaysOnTop(on);
    await windowManager.setOpacity(on ? p.overlayOpacity : 1.0);
    await windowManager.setSize(on ? const Size(560, 380) : const Size(1100, 720));
    if (mounted) setState(() {});
  }

  // ---------- settings ----------
  void _openSettings() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => StatefulBuilder(
        builder: (ctx, set) {
          void upd(VoidCallback f) {
            set(f);
            setState(() {});
          }

          Widget colorDot(int c) => GestureDetector(
                onTap: () => upd(() => p.textColor = c),
                child: Container(
                  width: 36,
                  height: 36,
                  margin: const EdgeInsets.only(right: 12),
                  decoration: BoxDecoration(
                    color: Color(c),
                    shape: BoxShape.circle,
                    border: Border.all(
                        color: p.textColor == c ? Colors.indigo : Colors.grey,
                        width: 3),
                  ),
                ),
              );

          Widget bgDot(int c) => GestureDetector(
                onTap: () => upd(() => p.bgColor = c),
                child: Container(
                  width: 36,
                  height: 36,
                  margin: const EdgeInsets.only(right: 12),
                  decoration: BoxDecoration(
                    color: Color(c),
                    shape: BoxShape.circle,
                    border: Border.all(
                        color: p.bgColor == c ? Colors.indigo : Colors.grey,
                        width: 3),
                  ),
                ),
              );

          return SafeArea(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.all(16),
              children: [
                Text('Font size: ${p.fontSize.round()}'),
                Slider(
                    min: 16, max: 120, value: p.fontSize,
                    onChanged: (v) => upd(() => p.fontSize = v)),
                Text('Speed: ${p.speed.round()} px/s'),
                Slider(
                    min: 10, max: 300, value: p.speed,
                    onChanged: (v) => upd(() => p.speed = v)),
                Text('Background dim: ${(p.bgOpacity * 100).round()}%'),
                Slider(
                    min: 0, max: 1, value: p.bgOpacity,
                    onChanged: (v) => upd(() => p.bgOpacity = v)),
                Text('Countdown: ${p.countdown}s'),
                Slider(
                    min: 0, max: 10, divisions: 10, value: p.countdown.toDouble(),
                    onChanged: (v) => upd(() => p.countdown = v.round())),
                Text('Line spacing: ${p.lineHeight.toStringAsFixed(1)}'),
                Slider(
                    min: 1.0, max: 3.0, value: p.lineHeight,
                    onChanged: (v) => upd(() => p.lineHeight = v)),
                Text('Side margin: ${p.margin.round()}'),
                Slider(
                    min: 0, max: 120, value: p.margin,
                    onChanged: (v) => upd(() => p.margin = v)),
                Row(children: [
                  const Text('Font  '),
                  DropdownButton<int>(
                    value: p.fontIdx,
                    items: const [
                      DropdownMenuItem(value: 0, child: Text('Default')),
                      DropdownMenuItem(value: 1, child: Text('Serif')),
                      DropdownMenuItem(value: 2, child: Text('Monospace')),
                      DropdownMenuItem(value: 3, child: Text('Clear sans')),
                    ],
                    onChanged: (v) => upd(() => p.fontIdx = v ?? 0),
                  ),
                ]),
                const SizedBox(height: 8),
                const Text('Text colour'),
                const SizedBox(height: 6),
                Row(children: [
                  colorDot(0xFFFFFFFF),
                  colorDot(0xFFFFEB3B),
                  colorDot(0xFF69F0AE),
                  colorDot(0xFF40C4FF),
                ]),
                const SizedBox(height: 8),
                const Text('Background colour'),
                const SizedBox(height: 6),
                Row(children: [
                  bgDot(0xFF000000),
                  bgDot(0xFF0D1B3E),
                  bgDot(0xFF0B2B1A),
                  bgDot(0xFF222222),
                ]),
                SwitchListTile(
                    title: const Text('Mirror text (prompter glass)'),
                    value: p.mirror,
                    onChanged: (v) => upd(() => p.mirror = v)),
                SwitchListTile(
                    title: const Text('Wide letter & word spacing (reading aid)'),
                    value: p.dyslexia,
                    onChanged: (v) => upd(() => p.dyslexia = v)),
                SwitchListTile(
                    title: const Text('Show camera behind text'),
                    value: p.showCamera,
                    onChanged: (v) {
                      upd(() => p.showCamera = v);
                      v ? _initCam() : _disposeCam();
                    }),
                const SizedBox(height: 8),
                const Text('Recording quality'),
                const SizedBox(height: 8),
                SegmentedButton<int>(
                  segments: const [
                    ButtonSegment(value: 0, label: Text('720p')),
                    ButtonSegment(value: 1, label: Text('1080p')),
                    ButtonSegment(value: 2, label: Text('4K · Pro')),
                  ],
                  selected: {p.resolution},
                  onSelectionChanged: (s) async {
                    final v = s.first;
                    if (recording) return;
                    if (v == 2 && !await Paywall.require(context, '4K recording')) {
                      return;
                    }
                    upd(() => p.resolution = v);
                    _initCam();
                  },
                ),
                if (Platform.isWindows) ...[
                  SwitchListTile(
                      title: const Text('Overlay mode (always on top) · Pro'),
                      subtitle: const Text(
                          'Small floating window over Zoom/OBS. Global hotkeys: Ctrl+Alt+Space, Up/Down, Home, +/-'),
                      value: p.overlay,
                      onChanged: (v) async {
                        await _setOverlay(v);
                        set(() {});
                      }),
                  if (p.overlay) ...[
                    Text('Window opacity: ${(p.overlayOpacity * 100).round()}%'),
                    Slider(
                        min: 0.3, max: 1, value: p.overlayOpacity,
                        onChanged: (v) {
                          upd(() => p.overlayOpacity = v);
                          windowManager.setOpacity(v);
                        }),
                  ],
                ],
              ],
            ),
          );
        },
      ),
    ).then((_) => widget.store.savePrefs());
  }

  // ---------- UI ----------
  Widget _cameraLayer() {
    final c = cam;
    if (c == null || !c.value.isInitialized || c.value.previewSize == null) {
      return const SizedBox.shrink();
    }
    final ps = c.value.previewSize!;
    final swap = Platform.isAndroid || Platform.isIOS;
    return Positioned.fill(
      child: ClipRect(
        child: FittedBox(
          fit: BoxFit.cover,
          child: SizedBox(
            width: swap ? ps.height : ps.width,
            height: swap ? ps.width : ps.height,
            child: CameraPreview(c),
          ),
        ),
      ),
    );
  }

  InlineSpan _scriptSpan(TextStyle base) {
    final body = widget.script.body;
    final spans = <InlineSpan>[];
    var i = 0;
    for (final m in _cue.allMatches(body)) {
      if (m.start > i) spans.add(TextSpan(text: body.substring(i, m.start)));
      spans.add(TextSpan(
        text: '[${m.group(1)}]',
        style: TextStyle(
          color: Colors.amberAccent,
          fontSize: base.fontSize! * 0.6,
          fontStyle: FontStyle.italic,
        ),
      ));
      i = m.end;
    }
    if (i < body.length) spans.add(TextSpan(text: body.substring(i)));
    return TextSpan(style: base, children: spans);
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final win = Platform.isWindows;
    final family = [
      null,
      win ? 'Georgia' : 'serif',
      win ? 'Consolas' : 'monospace',
      win ? 'Verdana' : 'sans-serif-medium',
    ][p.fontIdx];
    final style = TextStyle(
      fontFamily: family,
      fontSize: inPip ? p.fontSize * 0.6 : p.fontSize,
      color: Color(p.textColor),
      fontWeight: FontWeight.w600,
      height: p.dyslexia ? (p.lineHeight < 1.8 ? 1.8 : p.lineHeight) : p.lineHeight,
      letterSpacing: p.dyslexia ? 2 : 0,
      wordSpacing: p.dyslexia ? 8 : 0,
    );

    Widget text = SingleChildScrollView(
      controller: _sc,
      padding: EdgeInsets.fromLTRB(
          p.margin, size.height * 0.35, p.margin, size.height * 0.65),
      child: Text.rich(_scriptSpan(style), textAlign: TextAlign.center),
    );
    if (p.mirror) text = Transform.flip(flipX: true, child: text);

    Widget icon(IconData i, VoidCallback f, {Color? color, String? tip}) =>
        ExcludeFocus(
            child: IconButton(
                tooltip: tip, icon: Icon(i, color: color), iconSize: 28, onPressed: f));

    return PopScope(
      canPop: !recording,
      onPopInvokedWithResult: (didPop, _) async {
        if (!didPop) {
          await _toggleRec();
          if (mounted) Navigator.pop(context);
        }
      },
      child: CallbackShortcuts(
        bindings: {
          // keyboard + Bluetooth clickers / page turners / foot pedals
          const SingleActivator(LogicalKeyboardKey.space): _togglePlay,
          const SingleActivator(LogicalKeyboardKey.enter): _togglePlay,
          const SingleActivator(LogicalKeyboardKey.mediaPlayPause): _togglePlay,
          const SingleActivator(LogicalKeyboardKey.pageDown): () => _page(1),
          const SingleActivator(LogicalKeyboardKey.pageUp): () => _page(-1),
          const SingleActivator(LogicalKeyboardKey.arrowRight): () => _page(1),
          const SingleActivator(LogicalKeyboardKey.arrowLeft): () => _page(-1),
          const SingleActivator(LogicalKeyboardKey.home): _restart,
          const SingleActivator(LogicalKeyboardKey.arrowUp): () => _speed(10),
          const SingleActivator(LogicalKeyboardKey.arrowDown): () => _speed(-10),
          const SingleActivator(LogicalKeyboardKey.equal): () => _font(4),
          const SingleActivator(LogicalKeyboardKey.minus): () => _font(-4),
          const SingleActivator(LogicalKeyboardKey.escape): () =>
              Navigator.maybePop(context),
        },
        child: Focus(
          autofocus: true,
          child: Scaffold(
            backgroundColor: Colors.black,
            body: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: () => setState(() => showUi = !showUi),
              child: Stack(
                children: [
                  inPip ? const SizedBox.shrink() : _cameraLayer(),
                  Positioned.fill(
                    child: IgnorePointer(
                      child: Container(
                        color: Color(p.bgColor)
                            .withAlpha(inPip ? 255 : (p.bgOpacity * 255).round()),
                      ),
                    ),
                  ),
                  Positioned.fill(child: text),
                  Positioned(
                    top: size.height * 0.35,
                    left: 0,
                    right: 0,
                    child: IgnorePointer(
                      child: Container(
                          height: 2, color: Colors.redAccent.withAlpha(140)),
                    ),
                  ),
                  if (countdown != null)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: Center(
                          child: Text('$countdown',
                              style: const TextStyle(
                                  fontSize: 160,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white70)),
                        ),
                      ),
                    ),
                  if (recording)
                    const Positioned(
                      top: 40,
                      right: 20,
                      child: Icon(Icons.fiber_manual_record, color: Colors.red),
                    ),
                  if (showUi && !inPip)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: Container(
                        color: Colors.black87,
                        child: SafeArea(
                          top: false,
                          child: Wrap(
                            alignment: WrapAlignment.center,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              icon(Icons.arrow_back,
                                  () => Navigator.maybePop(context)),
                              icon(Icons.replay, _restart, tip: 'Restart'),
                              icon(Icons.remove, () => _speed(-10), tip: 'Slower'),
                              icon(
                                  (playing || countdown != null)
                                      ? Icons.pause_circle
                                      : Icons.play_circle,
                                  _togglePlay,
                                  tip: 'Play / pause'),
                              icon(Icons.add, () => _speed(10), tip: 'Faster'),
                              Text('${p.speed.round()}'),
                              icon(Icons.mic, _toggleVoice,
                                  color: voiceOn ? Colors.greenAccent : null,
                                  tip: 'Voice-follow'),
                              icon(
                                  recording ? Icons.stop_circle : Icons.videocam,
                                  _toggleRec,
                                  color: recording ? Colors.red : null,
                                  tip: 'Record'),
                              icon(Icons.cameraswitch, _switchCamera,
                                  tip: 'Front / back camera'),
                              if (Platform.isAndroid)
                                icon(Icons.picture_in_picture_alt, _enterPip,
                                    tip: 'Picture-in-Picture'),
                              icon(Icons.wifi_tethering, _toggleRemote,
                                  color: _remote != null ? Colors.greenAccent : null,
                                  tip: 'Phone remote'),
                              icon(Icons.tune, _openSettings, tip: 'Settings'),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
