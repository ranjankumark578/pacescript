import 'package:flutter/material.dart';
import '../store.dart';
import '../templates.dart';
import 'prompter_screen.dart';

class EditorScreen extends StatefulWidget {
  final Store store;
  final Script script;
  const EditorScreen({super.key, required this.store, required this.script});

  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen> {
  late final TextEditingController _title =
      TextEditingController(text: widget.script.title);
  late final TextEditingController _body =
      TextEditingController(text: widget.script.body);

  void _save() {
    widget.script.title = _title.text;
    widget.script.body = _body.text;
    widget.store.save(widget.script);
  }

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Script'),
        actions: [
          IconButton(
            tooltip: 'Start prompter',
            icon: const Icon(Icons.play_arrow),
            onPressed: () {
              if (_body.text.trim().isEmpty) return;
              _save();
              Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => PrompterScreen(
                        store: widget.store, script: widget.script)),
              );
            },
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            TextField(
              controller: _title,
              decoration: const InputDecoration(labelText: 'Title'),
              onChanged: (_) => _save(),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: TextField(
                controller: _body,
                maxLines: null,
                expands: true,
                textAlignVertical: TextAlignVertical.top,
                decoration: const InputDecoration(
                  hintText: 'Type or paste your script...\n\nTip: wrap director cues in [[double brackets]] — they show in colour and are skipped by voice-follow.',
                  border: OutlineInputBorder(),
                ),
                onChanged: (_) {
                  _save();
                  setState(() {});
                },
              ),
            ),
            const SizedBox(height: 8),
            Text(
                '${widget.script.wordCount} words · about ${readTime(widget.script.wordCount)} at 150 wpm'),
          ],
        ),
      ),
    );
  }
}
