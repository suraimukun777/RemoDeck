import 'package:flutter/material.dart';
import 'package:remodeck/services/settings_store.dart';
import 'package:remodeck/services/pro_service.dart';
import 'package:remodeck/services/purchase_service.dart';

/// Settings screen — mouse, appearance, pro, about.
class SettingsScreen extends StatefulWidget {
  final SettingsStore settingsStore;
  final ProService proService;
  final PurchaseService? purchaseService;

  const SettingsScreen({
    super.key,
    required this.settingsStore,
    required this.proService,
    this.purchaseService,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  // Design tokens
  static const _background = Color(0xFF0F1117);
  static const _surface = Color(0xFF1A1D27);
  static const _primary = Color(0xFF3B82F6);
  static const _text = Color(0xFFE2E8F0);
  static const _textMuted = Color(0xFF64748B);
  static const _border = Color(0xFF2A2E3B);

  bool get _isPro => widget.proService.isPro;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _background,
      appBar: AppBar(
        backgroundColor: _surface,
        title: const Text(
          'Settings',
          style: TextStyle(color: _text, fontWeight: FontWeight.bold),
        ),
        iconTheme: const IconThemeData(color: _text),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Mouse section
          _sectionHeader('Mouse'),
          const SizedBox(height: 8),
          _buildCard([
            _sliderRow(
              label: 'Sensitivity',
              value: widget.settingsStore.sensitivity,
              min: 0.5,
              max: 3.0,
              locked: !_isPro,
              onChanged: (v) {
                widget.settingsStore.setSensitivity(v);
                setState(() {});
              },
            ),
            const Divider(color: _border, height: 1),
            _switchRow(
              label: 'Acceleration',
              value: widget.settingsStore.acceleration,
              locked: !_isPro,
              onChanged: (v) {
                widget.settingsStore.setAcceleration(v);
                setState(() {});
              },
            ),
          ]),
          const SizedBox(height: 24),

          // Appearance section
          _sectionHeader('Appearance'),
          const SizedBox(height: 8),
          _buildCard([
            _switchRow(
              label: 'Dark Mode',
              value: widget.settingsStore.darkMode,
              locked: !_isPro,
              onChanged: (v) {
                widget.settingsStore.setDarkMode(v);
                setState(() {});
              },
            ),
          ]),
          const SizedBox(height: 24),

          // Pro section
          if (!_isPro) ...[
            _sectionHeader('Pro'),
            const SizedBox(height: 8),
            _buildCard([
              ListTile(
                title: const Text(
                  'Upgrade to Pro',
                  style: TextStyle(color: _text),
                ),
                subtitle: Text(
                  widget.purchaseService?.price ?? '\$4.99',
                  style: const TextStyle(color: _textMuted, fontSize: 12),
                ),
                trailing: const Icon(Icons.star, color: Colors.amber),
                onTap: () => widget.purchaseService?.buyPro(),
              ),
              const Divider(color: _border, height: 1),
              ListTile(
                title: const Text(
                  'Restore Purchases',
                  style: TextStyle(color: _text),
                ),
                leading: const Icon(Icons.restore, color: _textMuted, size: 16),
                onTap: () => widget.purchaseService?.restorePurchases(),
              ),
            ]),
            const SizedBox(height: 24),
          ],

          // About section
          _sectionHeader('About'),
          const SizedBox(height: 8),
          _buildCard([
            const ListTile(
              title: Text('RemoDeck v0.1.0', style: TextStyle(color: _text)),
              subtitle: Text(
                'Remote control your PC',
                style: TextStyle(color: _textMuted, fontSize: 12),
              ),
            ),
          ]),
        ],
      ),
    );
  }

  Widget _sectionHeader(String title) {
    return Text(
      title.toUpperCase(),
      style: const TextStyle(
        color: _textMuted,
        fontSize: 11,
        letterSpacing: 2,
        fontWeight: FontWeight.w600,
      ),
    );
  }

  Widget _buildCard(List<Widget> children) {
    return Container(
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
      ),
      child: Column(children: children),
    );
  }

  Widget _sliderRow({
    required String label,
    required double value,
    required double min,
    required double max,
    required bool locked,
    required ValueChanged<double> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: Row(
              children: [
                Text(label, style: const TextStyle(color: _text)),
                if (locked) ...[
                  const SizedBox(width: 6),
                  const Icon(Icons.lock, color: _textMuted, size: 14),
                ],
              ],
            ),
          ),
          Expanded(
            flex: 5,
            child: SliderTheme(
              data: SliderThemeData(
                activeTrackColor: locked ? _textMuted : _primary,
                inactiveTrackColor: _border,
                thumbColor: locked ? _textMuted : _primary,
                trackHeight: 4,
              ),
              child: Slider(
                value: value,
                min: min,
                max: max,
                onChanged: locked ? null : onChanged,
              ),
            ),
          ),
          SizedBox(
            width: 36,
            child: Text(
              value.toStringAsFixed(1),
              style: const TextStyle(color: _textMuted, fontSize: 12),
              textAlign: TextAlign.right,
            ),
          ),
        ],
      ),
    );
  }

  Widget _switchRow({
    required String label,
    required bool value,
    required bool locked,
    required ValueChanged<bool> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Row(
              children: [
                Text(label, style: const TextStyle(color: _text)),
                if (locked) ...[
                  const SizedBox(width: 6),
                  const Icon(Icons.lock, color: _textMuted, size: 14),
                ],
              ],
            ),
          ),
          Switch(
            value: value,
            onChanged: locked ? null : onChanged,
            activeColor: _primary,
          ),
        ],
      ),
    );
  }
}
