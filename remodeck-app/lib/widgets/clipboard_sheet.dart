import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:remodeck/models/message.dart';
import 'package:remodeck/screens/strings_tmp.dart';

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
  String _localClipboard = '';

  // Design tokens
  static const _surface = Color(0xFF1A1D27);
  static const _primary = Color(0xFF3B82F6);
  static const _text = Color(0xFFE2E8F0);
  static const _textMuted = Color(0xFF64748B);
  static const _border = Color(0xFF2A2E3B);

  @override
  void initState() {
    super.initState();
    _readLocalClipboard();
  }

  Future<void> _readLocalClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (mounted) {
      setState(() {
        _localClipboard = data?.text ?? '';
      });
    }
  }

  void _sendToPC() {
    if (_localClipboard.isEmpty) return;
    widget.onMessage(RemoDeckMessage.clipboardSync(_localClipboard));
  }

  Future<void> _copyToPhone() async {
    final text = widget.lastReceived.value;
    if (text == null || text.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(kCopied),
          duration: Duration(seconds: 1),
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
        builder: (context, received, _) => Column(
        children: [
          _buildCard(
            title: kPhoneToMac,
            icon: Icons.phone_android,
            content: _localClipboard.isEmpty
                ? kClipboardEmpty
                : _localClipboard,
            isPlaceholder: _localClipboard.isEmpty,
            buttonLabel: kSendToMac,
            buttonIcon: Icons.upload,
            onButton: _sendToPC,
            onRefresh: _readLocalClipboard,
          ),
          const SizedBox(height: 16),
          _buildCard(
            title: kMacToPhone,
            icon: Icons.computer,
            content: received?.isNotEmpty == true
                ? received!
                : kNothingReceived,
            isPlaceholder: received == null,
            buttonLabel: kCopyToPhone,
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
    VoidCallback? onRefresh,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: _primary, size: 20),
              const SizedBox(width: 8),
              Text(
                title,
                style: const TextStyle(
                  color: _text,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              if (onRefresh != null)
                IconButton(
                  icon: Icon(Icons.refresh, color: _textMuted, size: 20),
                  onPressed: onRefresh,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF0F1117),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              content,
              style: TextStyle(
                color: isPlaceholder ? _textMuted : _text,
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
              label: Text(buttonLabel),
              style: ElevatedButton.styleFrom(
                backgroundColor: _primary,
                foregroundColor: Colors.white,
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
