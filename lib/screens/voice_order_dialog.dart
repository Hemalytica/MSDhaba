import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import '../theme/app_theme.dart';
import '../models/models.dart';

/// Opens the Voice Order dialog. Returns the list of [MenuItem]s the user
/// confirmed (already expanded for quantity — e.g. "two cokes" returns the
/// Coke item twice), or null if the user cancelled.
Future<List<MenuItem>?> showVoiceOrderDialog(BuildContext context) {
  return showDialog<List<MenuItem>>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const _VoiceOrderDialog(),
  );
}

/// Very small number-word lexicon so "two cokes" / "three fries" works
/// without pulling in a full NLP dependency.
const Map<String, int> _numberWords = {
  'one': 1,
  'a': 1,
  'an': 1,
  'two': 2,
  'three': 3,
  'four': 4,
  'five': 5,
  'six': 6,
  'seven': 7,
  'eight': 8,
  'nine': 9,
  'ten': 10,
};

class _VoiceOrderDialog extends StatefulWidget {
  const _VoiceOrderDialog();

  @override
  State<_VoiceOrderDialog> createState() => _VoiceOrderDialogState();
}

class _VoiceOrderDialogState extends State<_VoiceOrderDialog> {
  final stt.SpeechToText _speech = stt.SpeechToText();
  bool _available = false;
  bool _listening = false;
  bool _initFailed = false;
  String _transcript = '';
  late final TextEditingController _editController;
  List<MenuItem> _matched = [];

  @override
  void initState() {
    super.initState();
    _editController = TextEditingController();
    _initSpeech();
  }

  Future<void> _initSpeech() async {
    try {
      final ok = await _speech.initialize(
        onStatus: (status) {
          if (status == 'done' || status == 'notListening') {
            if (mounted) setState(() => _listening = false);
          }
        },
        onError: (_) {
          if (mounted) setState(() => _listening = false);
        },
      );
      if (!mounted) return;
      setState(() => _available = ok);
      if (ok) _startListening();
    } catch (_) {
      if (mounted) setState(() => _initFailed = true);
    }
  }

  void _startListening() {
    if (!_available) return;
    setState(() => _listening = true);
    _speech.listen(
      onResult: (result) {
        setState(() {
          _transcript = result.recognizedWords;
          _editController.text = _transcript;
          _editController.selection = TextSelection.collapsed(
              offset: _editController.text.length);
          _matched = _matchMenuItems(_transcript);
        });
      },
      listenFor: const Duration(seconds: 20),
      pauseFor: const Duration(seconds: 3),
    );
  }

  void _stopListening() {
    _speech.stop();
    setState(() => _listening = false);
  }

  /// Naively splits the transcript into tokens, finds the longest menu-item
  /// name that appears as a substring near each match, and expands by any
  /// preceding number word ("two burgers" -> [Burger, Burger]).
  List<MenuItem> _matchMenuItems(String text) {
    final lower = text.toLowerCase();
    final words = lower.split(RegExp(r'\s+'));
    final results = <MenuItem>[];
    final usedRanges = <int>{};

    // Sort menu items by name length descending so longer/more specific
    // names ("club sandwich") are matched before short overlapping ones.
    final sortedMenu = [...SampleData.menuItems]
      ..sort((a, b) => b.name.length.compareTo(a.name.length));

    for (final item in sortedMenu) {
      final nameLower = item.name.toLowerCase();
      final idx = lower.indexOf(nameLower);
      if (idx == -1) continue;
      // Skip if this region of text was already claimed by a longer match.
      final range = List.generate(nameLower.length, (i) => idx + i);
      if (range.any(usedRanges.contains)) continue;
      usedRanges.addAll(range);

      // Look at the word(s) immediately before the match for a quantity.
      int qty = 1;
      final before = lower.substring(0, idx).trim();
      if (before.isNotEmpty) {
        final beforeWords = before.split(RegExp(r'\s+'));
        final lastWord = beforeWords.last;
        if (_numberWords.containsKey(lastWord)) {
          qty = _numberWords[lastWord]!;
        } else {
          final n = int.tryParse(lastWord);
          if (n != null && n > 0 && n <= 20) qty = n;
        }
      }
      for (var i = 0; i < qty; i++) {
        results.add(item);
      }
    }
    // Preserve a stable, readable order (by first appearance in transcript).
    results.sort((a, b) =>
        lower.indexOf(a.name.toLowerCase()).compareTo(
            lower.indexOf(b.name.toLowerCase())));
    return results;
  }

  void _removeMatch(int index) {
    setState(() => _matched.removeAt(index));
  }

  @override
  void dispose() {
    _speech.stop();
    _editController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Row(
        children: [
          Icon(_listening ? Icons.mic : Icons.mic_none,
              color: _listening ? AppColors.errorRed : AppColors.primaryOrange),
          const SizedBox(width: 8),
          const Text('Voice Order'),
        ],
      ),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_initFailed || !_available && !_listening)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  _initFailed
                      ? 'Microphone unavailable on this device. You can still type the order below.'
                      : 'Tap the mic to start speaking, or type the order below.',
                  style: const TextStyle(
                      fontSize: 12, color: AppColors.mediumGray),
                ),
              ),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _editController,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      isDense: true,
                      hintText: 'e.g. "two burgers and a coke"',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (v) {
                      _transcript = v;
                      setState(() => _matched = _matchMenuItems(v));
                    },
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  iconSize: 32,
                  icon: Icon(
                    _listening ? Icons.stop_circle : Icons.mic,
                    color: AppColors.primaryOrange,
                  ),
                  onPressed: _available
                      ? (_listening ? _stopListening : _startListening)
                      : null,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text('Matched items',
                style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                    color: AppDynamic.textPrimary(context))),
            const SizedBox(height: 6),
            if (_matched.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Text('No matches yet.',
                    style:
                        TextStyle(fontSize: 12, color: AppColors.mediumGray)),
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 160),
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: _matched.length,
                  itemBuilder: (_, i) {
                    final item = _matched[i];
                    return ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading:
                          Text(item.emoji, style: const TextStyle(fontSize: 20)),
                      title: Text(item.name,
                          style: const TextStyle(fontSize: 13)),
                      trailing: IconButton(
                        icon: const Icon(Icons.close,
                            size: 18, color: AppColors.errorRed),
                        onPressed: () => _removeMatch(i),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            _speech.stop();
            Navigator.pop(context, null);
          },
          child: const Text('Cancel'),
        ),
        FilledButton.icon(
          onPressed: _matched.isEmpty
              ? null
              : () {
                  _speech.stop();
                  Navigator.pop(context, _matched);
                },
          icon: const Icon(Icons.check),
          label: const Text('Confirm'),
          style:
              FilledButton.styleFrom(backgroundColor: AppColors.accentGreen),
        ),
      ],
    );
  }
}
