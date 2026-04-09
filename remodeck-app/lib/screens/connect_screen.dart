import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:remodeck/services/connection_store.dart';
import 'package:remodeck/services/pro_service.dart';

/// Connect screen — IP entry, QR scan, connection history.
class ConnectScreen extends StatefulWidget {
  final ConnectionStore connectionStore;
  final ProService proService;
  final void Function(String url) onConnect;

  const ConnectScreen({
    super.key,
    required this.connectionStore,
    required this.proService,
    required this.onConnect,
  });

  @override
  State<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends State<ConnectScreen> {
  final _ipController = TextEditingController();
  bool _showScanner = false;

  // Design tokens
  static const _background = Color(0xFF0F1117);
  static const _surface = Color(0xFF1A1D27);
  static const _primary = Color(0xFF3B82F6);
  static const _text = Color(0xFFE2E8F0);
  static const _textMuted = Color(0xFF64748B);
  static const _border = Color(0xFF2A2E3B);

  @override
  void initState() {
    super.initState();
    final lastUrl = widget.connectionStore.lastUrl;
    if (lastUrl != null) {
      _ipController.text = lastUrl.replaceFirst('ws://', '');
    }
  }

  @override
  void dispose() {
    _ipController.dispose();
    super.dispose();
  }

  void _connectManual() {
    final text = _ipController.text.trim();
    if (text.isEmpty) return;
    final url = text.startsWith('ws://') ? text : 'ws://$text';
    widget.onConnect(url);
  }

  void _onQrDetect(String code) {
    setState(() => _showScanner = false);
    final url = code.startsWith('ws://') ? code : 'ws://$code';
    widget.onConnect(url);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _background,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
          child: Column(
            children: [
              const SizedBox(height: 40),
              // Logo / icon
              Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  color: _primary.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Icon(
                  Icons.desktop_mac,
                  color: _primary,
                  size: 40,
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'RemoDeck',
                style: TextStyle(
                  color: _text,
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Remote control your PC',
                style: TextStyle(color: _textMuted, fontSize: 14),
              ),
              const SizedBox(height: 40),

              // QR Scanner
              if (_showScanner) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: SizedBox(
                    height: 200,
                    child: MobileScanner(
                      onDetect: (capture) {
                        final barcode = capture.barcodes.firstOrNull;
                        if (barcode?.rawValue != null) {
                          _onQrDetect(barcode!.rawValue!);
                        }
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 16),
              ],

              // Scan QR Code button
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  onPressed: () => setState(() => _showScanner = !_showScanner),
                  icon: Icon(
                    _showScanner ? Icons.close : Icons.qr_code_scanner,
                    size: 20,
                  ),
                  label: Text(_showScanner ? 'Close Scanner' : 'Scan QR Code'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _primary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    elevation: 0,
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // IP text input
              TextField(
                controller: _ipController,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: _text,
                  fontFamily: 'JetBrains Mono',
                  fontSize: 16,
                ),
                decoration: InputDecoration(
                  hintText: '192.168.1.100:8765',
                  hintStyle: TextStyle(
                    color: _textMuted,
                    fontFamily: 'JetBrains Mono',
                  ),
                  filled: true,
                  fillColor: _surface,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: _border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: _border),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: _primary),
                  ),
                ),
                onSubmitted: (_) => _connectManual(),
              ),
              const SizedBox(height: 12),

              // Manual Entry button
              SizedBox(
                width: double.infinity,
                height: 48,
                child: OutlinedButton(
                  onPressed: _connectManual,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _primary,
                    side: BorderSide(color: _primary),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text('Manual Entry'),
                ),
              ),
              const SizedBox(height: 32),

              // Connection history
              if (widget.proService.isPro) _buildHistory(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHistory() {
    final history = widget.connectionStore.history.take(3).toList();
    if (history.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'RECENT CONNECTIONS',
          style: TextStyle(
            color: _textMuted,
            fontSize: 11,
            letterSpacing: 2,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        for (final url in history)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: InkWell(
              onTap: () => widget.onConnect(url),
              borderRadius: BorderRadius.circular(10),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _border),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.history, color: _textMuted, size: 18),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        url,
                        style: const TextStyle(
                          color: _text,
                          fontFamily: 'JetBrains Mono',
                          fontSize: 13,
                        ),
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right,
                      color: _textMuted,
                      size: 18,
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// PIN entry dialog — 4 digit PIN input.
class PinDialog extends StatefulWidget {
  const PinDialog({super.key});

  @override
  State<PinDialog> createState() => _PinDialogState();
}

class _PinDialogState extends State<PinDialog> {
  final _controller = TextEditingController();

  static const _surface = Color(0xFF1A1D27);
  static const _primary = Color(0xFF3B82F6);
  static const _text = Color(0xFFE2E8F0);
  static const _textMuted = Color(0xFF64748B);
  static const _border = Color(0xFF2A2E3B);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: _surface,
      title: const Text(
        'Enter PIN',
        style: TextStyle(color: _text, fontSize: 18),
        textAlign: TextAlign.center,
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'Enter the 4-digit PIN shown on your PC',
            style: TextStyle(color: _textMuted, fontSize: 13),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _controller,
            textAlign: TextAlign.center,
            keyboardType: TextInputType.number,
            maxLength: 4,
            autofocus: true,
            style: const TextStyle(
              color: _text,
              fontFamily: 'JetBrains Mono',
              fontSize: 32,
              letterSpacing: 12,
            ),
            decoration: InputDecoration(
              counterText: '',
              filled: true,
              fillColor: const Color(0xFF0F1117),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(color: _border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(color: _border),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(color: _primary),
              ),
            ),
            onChanged: (value) {
              if (value.length == 4) {
                Navigator.of(context).pop(value);
              }
            },
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(null),
          child: const Text('Cancel', style: TextStyle(color: _textMuted)),
        ),
        ElevatedButton(
          onPressed: () {
            if (_controller.text.length == 4) {
              Navigator.of(context).pop(_controller.text);
            }
          },
          style: ElevatedButton.styleFrom(
            backgroundColor: _primary,
            foregroundColor: Colors.white,
          ),
          child: const Text('Connect'),
        ),
      ],
    );
  }
}
