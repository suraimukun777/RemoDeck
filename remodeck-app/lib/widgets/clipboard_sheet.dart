import 'dart:convert';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:remodeck/models/message.dart';
import 'package:remodeck/protocol/frame_cipher.dart';
import 'package:remodeck/l10n/messages.dart';
import 'package:remodeck/theme.dart';

/// Clipboard sheet — bidirectional clipboard sync between phone and PC.
class ClipboardSheet extends StatefulWidget {
  final void Function(RemoDeckMessage message) onMessage;
  final ValueListenable<String?> lastReceived;

  const ClipboardSheet({
    super.key,
    required this.onMessage,
    required this.lastReceived,
  });

  @override
  State<ClipboardSheet> createState() => _ClipboardSheetState();
}

class _ClipboardSheetState extends State<ClipboardSheet> {
  /// What was last sent (null: nothing sent yet). The clipboard is read only
  /// when the user taps send, so iOS shows its paste notice only then.
  String? _sent;
  bool _sentEmpty = false;
  bool _tooLarge = false;

  RemoDeckColors get _c => RemoDeckColors.of(context);
  AppLocalizations get _l => AppLocalizations.of(context);

  Future<void> _sendToPC() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text ?? '';
    if (!mounted) return;
    final message = RemoDeckMessage.clipboardSync(text);
    // The session drops a message that doesn't fit one encrypted frame
    // (§5.1); say so here instead of looking as if it was sent.
    final tooLarge =
        utf8.encode(message.toJson()).length > FrameCipher.maxPlaintextBytes;
    setState(() {
      _sentEmpty = text.isEmpty;
      _tooLarge = tooLarge;
      _sent = text.isEmpty || tooLarge ? null : text;
    });
    if (text.isEmpty || tooLarge) return;
    widget.onMessage(message);
  }

  Future<void> _copyToPhone() async {
    final text = widget.lastReceived.value;
    if (text == null || text.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_l.copied, maxLines: 1),
          duration: const Duration(seconds: 1),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: ValueListenableBuilder<String?>(
        valueListenable: widget.lastReceived,
        builder:
            (context, received, _) => Column(
              children: [
                _buildCard(
                  title: _l.phoneToMac,
                  icon: Icons.phone_android,
                  content:
                      _sent ??
                      (_tooLarge
                          ? _l.clipboardTooLarge
                          : _sentEmpty
                          ? _l.clipboardEmpty
                          : _l.clipboardSendHint),
                  isPlaceholder: _sent == null,
                  buttonLabel: _l.sendToMac,
                  buttonIcon: Icons.upload,
                  onButton: _sendToPC,
                ),
                const SizedBox(height: 16),
                _buildCard(
                  title: _l.macToPhone,
                  icon: Icons.computer,
                  content:
                      received?.isNotEmpty == true
                          ? received!
                          : _l.nothingReceived,
                  isPlaceholder: received == null,
                  buttonLabel: _l.copyToPhone,
                  buttonIcon: Icons.download,
                  onButton: _copyToPhone,
                ),
              ],
            ),
      ),
    );
  }

  Widget _buildCard({
    required String title,
    required IconData icon,
    required String content,
    required bool isPlaceholder,
    required String buttonLabel,
    required IconData buttonIcon,
    required VoidCallback onButton,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _c.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: _c.primary, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: _c.text,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: _c.background,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              content,
              key: const Key('clipboard_body'),
              style: TextStyle(
                color: isPlaceholder ? _c.textMuted : _c.text,
                fontSize: 14,
              ),
              maxLines: 5,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: onButton,
              icon: Icon(buttonIcon, size: 18),
              label: Text(buttonLabel, maxLines: 1, softWrap: false),
              style: ElevatedButton.styleFrom(
                backgroundColor: _c.primaryFill,
                foregroundColor: _c.onPrimary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                padding: const EdgeInsets.symmetric(vertical: 12),
                elevation: 0,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
