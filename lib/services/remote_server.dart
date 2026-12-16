import 'dart:convert';
import 'dart:io';
import 'dart:math';

/// Tiny local HTTP server. A second phone/tablet/PC on the same Wi-Fi opens the
/// URL in any browser and controls the prompter. Protected by a random PIN.
class RemoteServer {
  final void Function(String cmd) onCommand;
  final Map<String, dynamic> Function() status;
  HttpServer? _server;
  final String pin = (Random.secure().nextInt(9000) + 1000).toString();

  RemoteServer({required this.onCommand, required this.status});

  Future<String?> start() async {
    for (var port = 8765; port < 8775; port++) {
      try {
        _server = await HttpServer.bind(InternetAddress.anyIPv4, port);
        _server!.listen(_handle, onError: (_) {});
        final ip = await _localIp();
        if (ip == null) {
          await stop();
          return null;
        }
        return 'http://$ip:$port/?pin=$pin';
      } catch (_) {}
    }
    return null;
  }

  Future<void> stop() async {
    await _server?.close(force: true);
    _server = null;
  }

  Future<String?> _localIp() async {
    final ifs = await NetworkInterface.list(
        type: InternetAddressType.IPv4, includeLoopback: false);
    String? fallback;
    for (final i in ifs) {
      for (final a in i.addresses) {
        final s = a.address;
        if (s.startsWith('192.168.') || s.startsWith('10.') || s.startsWith('172.')) {
          return s;
        }
        fallback ??= s;
      }
    }
    return fallback;
  }

  void _handle(HttpRequest r) {
    try {
      if (r.uri.path == '/cmd') {
        if (r.uri.queryParameters['pin'] != pin) {
          r.response.statusCode = 403;
          r.response.write('{"error":"bad pin"}');
        } else {
          final c = r.uri.queryParameters['c'] ?? 'status';
          if (c != 'status') onCommand(c);
          r.response.headers.contentType = ContentType.json;
          r.response.write(jsonEncode(status()));
        }
      } else {
        r.response.headers.contentType = ContentType.html;
        r.response.write(_page);
      }
    } catch (_) {
    } finally {
      r.response.close();
    }
  }

  static const String _page = r'''<!doctype html><html><head>
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Teleprompter Remote</title>
<style>
body{font-family:sans-serif;background:#111;color:#fff;margin:0;padding:16px;text-align:center}
button{font-size:22px;margin:6px;padding:18px 0;width:46%;border:0;border-radius:14px;background:#3f51b5;color:#fff}
.big{width:96%;background:#2e7d32;font-size:28px}
#s{margin:12px;color:#aaa}
</style></head><body>
<h2>Teleprompter Remote</h2><div id="s">connecting...</div>
<button class="big" onclick="c('play')">Play / Pause</button>
<button onclick="c('slower')">Slower</button><button onclick="c('faster')">Faster</button>
<button onclick="c('up')">Scroll back</button><button onclick="c('down')">Scroll forward</button>
<button onclick="c('smaller')">Text -</button><button onclick="c('bigger')">Text +</button>
<button class="big" style="background:#555" onclick="c('restart')">Restart</button>
<script>
const pin=new URLSearchParams(location.search).get('pin')||'';
async function c(x){
  try{
    const r=await fetch('/cmd?c='+x+'&pin='+pin);
    if(r.status!==200){document.getElementById('s').textContent='wrong PIN';return;}
    const j=await r.json();
    document.getElementById('s').textContent=(j.playing?'Playing':'Paused')+' | speed '+j.speed+' | font '+j.font;
  }catch(e){document.getElementById('s').textContent='disconnected';}
}
setInterval(function(){c('status')},1500);c('status');
</script></body></html>''';
}
