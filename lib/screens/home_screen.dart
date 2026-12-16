import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:in_app_review/in_app_review.dart';
import 'package:url_launcher/url_launcher.dart';
import '../app_info.dart';
import '../services/importer.dart';
import '../services/pro.dart';
import '../store.dart';
import '../templates.dart';
import 'about_screen.dart';
import 'editor_screen.dart';
import 'prompter_screen.dart';

class HomeScreen extends StatelessWidget {
  final Store store;
  const HomeScreen({super.key, required this.store});

  String _newId() => DateTime.now().microsecondsSinceEpoch.toString();

  void _open(BuildContext c, Script s) => Navigator.push(
      c, MaterialPageRoute(builder: (_) => EditorScreen(store: store, script: s)));

  void _err(BuildContext c, Object e) {
    if (c.mounted) {
      ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _import(BuildContext c) async {
    try {
      final picked = await Importer.pick();
      if (picked == null) return;
      if (picked.needsPro) {
        if (!c.mounted) return;
        if (!await Paywall.require(c, 'PDF / DOCX import')) return;
      }
      final text = await Importer.extract(picked);
      final s = Script(id: _newId(), title: picked.title, body: text);
      store.save(s);
      if (c.mounted) _open(c, s);
    } catch (e) {
      _err(c, 'Import failed: $e');
    }
  }

  Future<void> _paste(BuildContext c) async {
    final d = await Clipboard.getData('text/plain');
    final t = d?.text?.trim() ?? '';
    if (t.isEmpty) {
      _err(c, 'Clipboard is empty.');
      return;
    }
    final s = Script(id: _newId(), title: 'Pasted script', body: t);
    store.save(s);
    if (c.mounted) _open(c, s);
  }

  void _templates(BuildContext c) {
    showModalBottomSheet(
      context: c,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const ListTile(title: Text('Start from a template')),
            for (final t in kTemplates)
              ListTile(
                title: Text(t.title),
                onTap: () {
                  Navigator.pop(ctx);
                  final s = Script(id: _newId(), title: t.title, body: t.body);
                  store.save(s);
                  _open(c, s);
                },
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _rate(BuildContext c) async {
    try {
      final r = InAppReview.instance;
      if (await r.isAvailable()) {
        await r.requestReview();
      } else {
        await r.openStoreListing(
            microsoftStoreId: kMicrosoftStoreId.isEmpty ? null : kMicrosoftStoreId);
      }
    } catch (e) {
      _err(c, 'Could not open the store: $e');
    }
  }

  Future<void> _support(BuildContext c) async {
    final ok = await launchUrl(Uri(
        scheme: 'mailto',
        path: kSupportEmail,
        query: 'subject=${Uri.encodeComponent('$kAppName support')}'));
    if (!ok) _err(c, 'No email app found. Write to $kSupportEmail');
  }

  Future<void> _privacy(BuildContext c) async {
    final ok = await launchUrl(Uri.parse(kPrivacyUrl),
        mode: LaunchMode.externalApplication);
    if (!ok) _err(c, 'Could not open $kPrivacyUrl');
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final list = store.scripts;
        return Scaffold(
          appBar: AppBar(
            title: const Text(kAppName),
            actions: [
              PopupMenuButton<String>(
                onSelected: (v) {
                  if (v == 'import') _import(context);
                  if (v == 'paste') _paste(context);
                  if (v == 'pro') {
                    if (ProService.I.isPro) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                          content: Text(ProService.I.windowsFree
                              ? 'All features are included on Windows.'
                              : 'Pro is active. Thank you!')));
                    } else {
                      Paywall.require(context, 'Pro');
                    }
                  }
                  if (v == 'template') _templates(context);
                  if (v == 'rate') _rate(context);
                  if (v == 'support') _support(context);
                  if (v == 'privacy') _privacy(context);
                  if (v == 'about') {
                    Navigator.push(context,
                        MaterialPageRoute(builder: (_) => const AboutScreen()));
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(
                      value: 'import',
                      child: Text('Import file (txt, md, pdf, docx)')),
                  PopupMenuItem(value: 'paste', child: Text('Paste from clipboard')),
                  PopupMenuItem(value: 'template', child: Text('New from template')),
                  PopupMenuItem(value: 'pro', child: Text('Go Pro')),
                  PopupMenuItem(value: 'rate', child: Text('Rate this app')),
                  PopupMenuItem(value: 'support', child: Text('App support')),
                  PopupMenuItem(value: 'privacy', child: Text('Privacy policy')),
                  PopupMenuItem(value: 'about', child: Text('About & licenses')),
                ],
              ),
            ],
          ),
          body: list.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(32),
                    child: Text(
                      'No scripts yet.\nTap + to write one, or use the menu to import a file or paste text.\n\nNo ads. No account. Your scripts stay on your device.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              : ListView.builder(
                  itemCount: list.length,
                  itemBuilder: (_, i) {
                    final s = list[i];
                    return Dismissible(
                      key: ValueKey(s.id),
                      background: Container(color: Colors.red),
                      onDismissed: (_) => store.delete(s.id),
                      child: ListTile(
                        title: Text(s.title.isEmpty ? 'Untitled' : s.title),
                        subtitle: Text('${s.wordCount} words · ${readTime(s.wordCount)}'),
                        onTap: () => _open(context, s),
                        trailing: IconButton(
                          icon: const Icon(Icons.play_circle_fill, size: 32),
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) =>
                                    PrompterScreen(store: store, script: s)),
                          ),
                        ),
                      ),
                    );
                  },
                ),
          floatingActionButton: FloatingActionButton(
            onPressed: () => _open(context, Script(id: _newId())),
            child: const Icon(Icons.add),
          ),
        );
      },
    );
  }
}
