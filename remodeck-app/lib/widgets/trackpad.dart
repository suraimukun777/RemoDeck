import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:remodeck/models/message.dart';

class Trackpad extends StatefulWidget {
  final void Function(String jsonMessage) onMessage;
  final double sensitivity;

  const Trackpad({
    super.key,
    required this.onMessage,
    this.sensitivity = 1.0,
  });

  @override
  State<Trackpad> createState() => _TrackpadState();
}

enum _GestureMode { none, move, scroll, threeFingerSwipe }

class _TrackpadState extends State<Trackpad> {
  DateTime _lastMoveTime = DateTime.fromMillisecondsSinceEpoch(0);
  static const _moveInterval = Duration(milliseconds: 16);
  static const _noiseThreshold = 0.5;

  // Per-pointer position tracking (key = pointer ID).
  final Map<int, Offset> _pointerPositions = {};
  int _maxPointersInGesture = 0;
  _GestureMode _gestureMode = _GestureMode.none;

  // 3-finger swipe accumulator.
  double _threeFingerDx = 0;
  double _threeFingerDy = 0;
  bool _threeFingerFired = false;
  static const _swipeThreshold = 60.0;

  // Hold/drag state (timer-based, 300ms).
  bool _isDragging = false;
  Timer? _holdTimer;
  double _pointerMovedDistance = 0;
  static const _holdDuration = Duration(milliseconds: 300);
  static const _holdMoveThreshold = 8.0; // cancel hold if moved too much


  @override
  void dispose() {
    _holdTimer?.cancel();
    super.dispose();
  }

  // Design tokens
  static const _surface = Color(0xFF1A1D27);
  static const _primary = Color(0xFF3B82F6);
  static const _border = Color(0xFF2A2E3B);
  static const _text = Color(0xFFE2E8F0);
  static const _textMuted = Color(0xFF64748B);

  // ── Helpers ──

  void _sendMove(double dx, double dy) {
    final now = DateTime.now();
    if (now.difference(_lastMoveTime) < _moveInterval) return;
    if (dx.abs() < _noiseThreshold && dy.abs() < _noiseThreshold) return;
    _lastMoveTime = now;
    widget.onMessage(RemoDeckMessage.mouseMove(
      dx * widget.sensitivity,
      dy * widget.sensitivity,
    ).toJson());
  }

  void _sendClick(String button) {
    widget.onMessage(RemoDeckMessage.mouseClick(button).toJson());
  }

  void _sendDoubleClick() {
    widget.onMessage(RemoDeckMessage.mouseDoubleClick('left').toJson());
  }

  void _sendScroll(double dx, double dy) {
    final now = DateTime.now();
    if (now.difference(_lastMoveTime) < _moveInterval) return;
    if (dx.abs() < _noiseThreshold && dy.abs() < _noiseThreshold) return;
    _lastMoveTime = now;
    widget.onMessage(RemoDeckMessage.scroll(
      (-dx * 0.5).clamp(-20.0, 20.0),
      (-dy * 0.5).clamp(-20.0, 20.0),
    ).toJson());
  }

  void _handleThreeFingerSwipe(double dx, double dy) {
    _threeFingerDx += dx;
    _threeFingerDy += dy;
    if (_threeFingerFired) return;

    if (_threeFingerDx.abs() > _threeFingerDy.abs() &&
        _threeFingerDx.abs() > _swipeThreshold) {
      _threeFingerFired = true;
      HapticFeedback.mediumImpact();
      widget.onMessage(RemoDeckMessage.keyCombo(
        _threeFingerDx > 0 ? ['ctrl', 'right'] : ['ctrl', 'left'],
      ).toJson());
    } else if (_threeFingerDy.abs() > _threeFingerDx.abs() &&
        _threeFingerDy.abs() > _swipeThreshold) {
      _threeFingerFired = true;
      HapticFeedback.mediumImpact();
      widget.onMessage(RemoDeckMessage.keyCombo(
        _threeFingerDy < 0 ? ['ctrl', 'up'] : ['ctrl', 'down'],
      ).toJson());
    }
  }

  void _resetGesture() {
    _gestureMode = _GestureMode.none;
    _maxPointersInGesture = 0;
    _threeFingerDx = 0;
    _threeFingerDy = 0;
    _threeFingerFired = false;
  }

  _GestureMode _resolveMode() {
    if (_gestureMode != _GestureMode.none) return _gestureMode;
    // iOS intercepts 3-finger swipes for undo/redo, so treat 3+ as scroll
    if (_maxPointersInGesture >= 2) {
      _gestureMode = _GestureMode.scroll;
    } else {
      _gestureMode = _GestureMode.move;
    }
    return _gestureMode;
  }

  // ── Pointer event handlers (tracks ALL pointers independently) ──

  void _onPointerDown(PointerDownEvent e) {
    _pointerPositions[e.pointer] = e.localPosition;
    if (_pointerPositions.length > _maxPointersInGesture) {
      _maxPointersInGesture = _pointerPositions.length;
    }
    // Start hold timer for single-finger only
    if (_pointerPositions.length == 1 && !_isDragging) {
      _pointerMovedDistance = 0;
      _holdTimer?.cancel();
      _holdTimer = Timer(_holdDuration, () {
        if (_pointerPositions.length == 1 &&
            _pointerMovedDistance < _holdMoveThreshold) {
          _isDragging = true;
          HapticFeedback.mediumImpact();
          widget.onMessage(RemoDeckMessage.mouseDown('left').toJson());
        }
      });
    } else {
      // Multi-finger: cancel hold
      _holdTimer?.cancel();
    }
  }

  void _onPointerMove(PointerMoveEvent e) {
    final prev = _pointerPositions[e.pointer];
    if (prev == null) return;
    final dx = e.localPosition.dx - prev.dx;
    final dy = e.localPosition.dy - prev.dy;
    _pointerPositions[e.pointer] = e.localPosition;
    _pointerMovedDistance += dx.abs() + dy.abs();

    if (dx.abs() < _noiseThreshold && dy.abs() < _noiseThreshold) return;

    final mode = _resolveMode();
    switch (mode) {
      case _GestureMode.move:
        _sendMove(dx, dy);
        break;
      case _GestureMode.scroll:
        _sendScroll(dx, dy);
        break;
      case _GestureMode.threeFingerSwipe:
        _handleThreeFingerSwipe(dx, dy);
        break;
      case _GestureMode.none:
        break;
    }
  }

  void _onPointerUp(PointerUpEvent e) {
    _holdTimer?.cancel();
    if (_isDragging) {
      _isDragging = false;
      widget.onMessage(RemoDeckMessage.mouseUp('left').toJson());
    }
    _pointerPositions.remove(e.pointer);
    if (_pointerPositions.isEmpty) _resetGesture();
  }

  void _onPointerCancel(PointerCancelEvent e) {
    _holdTimer?.cancel();
    if (_isDragging) {
      _isDragging = false;
      widget.onMessage(RemoDeckMessage.mouseUp('left').toJson());
    }
    _pointerPositions.remove(e.pointer);
    if (_pointerPositions.isEmpty) _resetGesture();
  }

  // ── Build ──

  @override
  Widget build(BuildContext context) {
    return OrientationBuilder(
      builder: (context, orientation) {
        if (orientation == Orientation.landscape) {
          return Row(
            children: [
              Expanded(child: _buildTouchArea()),
              const SizedBox(width: 8),
              _buildClickButtonsVertical(),
            ],
          );
        }
        return Column(
          children: [
            Expanded(child: _buildTouchArea()),
            const SizedBox(height: 8),
            _buildSpaceSwitchRow(),
            const SizedBox(height: 8),
            _buildClickButtons(),
          ],
        );
      },
    );
  }

  Widget _buildTouchArea() {
    return Listener(
      onPointerDown: _onPointerDown,
      onPointerMove: _onPointerMove,
      onPointerUp: _onPointerUp,
      onPointerCancel: _onPointerCancel,
      child: GestureDetector(
        // Tap → left click
        onTap: () {
          HapticFeedback.lightImpact();
          _sendClick('left');
        },
        onDoubleTap: _sendDoubleClick,
        child: Container(
          width: double.infinity,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF1E2230), _surface],
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _primary.withValues(alpha: 0.08)),
          ),
          child: Center(
            child: Text(
              'Trackpad',
              style: TextStyle(color: _textMuted, fontSize: 13),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSpaceSwitchRow() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          _miniButton('◀ Space', () {
            widget.onMessage(RemoDeckMessage.keyCombo(['ctrl', 'left']).toJson());
          }),
          const SizedBox(width: 6),
          _miniButton('MC', () {
            widget.onMessage(RemoDeckMessage.keyCombo(['ctrl', 'up']).toJson());
          }),
          const SizedBox(width: 6),
          _miniButton('Space ▶', () {
            widget.onMessage(RemoDeckMessage.keyCombo(['ctrl', 'right']).toJson());
          }),
        ],
      ),
    );
  }

  Widget _miniButton(String label, VoidCallback onPressed) {
    return Expanded(
      child: SizedBox(
        height: 34,
        child: ElevatedButton(
          onPressed: () {
            HapticFeedback.lightImpact();
            onPressed();
          },
          style: ElevatedButton.styleFrom(
            backgroundColor: _surface,
            foregroundColor: _textMuted,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
              side: BorderSide(color: _border),
            ),
            elevation: 0,
            padding: EdgeInsets.zero,
          ),
          child: Text(label, style: const TextStyle(fontSize: 11)),
        ),
      ),
    );
  }

  Widget _buildClickButtons() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(
        children: [
          _clickButton('L', 'left', const Key('btn_left_click')),
          const SizedBox(width: 8),
          _clickButton('M', 'middle', const Key('btn_middle_click')),
          const SizedBox(width: 8),
          _clickButton('R', 'right', const Key('btn_right_click')),
        ],
      ),
    );
  }

  Widget _buildClickButtonsVertical() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _clickButtonVertical('L', 'left', const Key('btn_left_click')),
          const SizedBox(height: 8),
          _clickButtonVertical('M', 'middle', const Key('btn_middle_click')),
          const SizedBox(height: 8),
          _clickButtonVertical('R', 'right', const Key('btn_right_click')),
        ],
      ),
    );
  }

  Widget _clickButton(String label, String button, Key key) {
    return Expanded(
      child: SizedBox(
        height: 48,
        child: ElevatedButton(
          key: key,
          onPressed: () {
            HapticFeedback.mediumImpact();
            _sendClick(button);
          },
          style: ElevatedButton.styleFrom(
            backgroundColor: _surface,
            foregroundColor: _text,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
              side: BorderSide(color: _border),
            ),
            elevation: 0,
          ),
          child: Text(label),
        ),
      ),
    );
  }

  Widget _clickButtonVertical(String label, String button, Key key) {
    return SizedBox(
      width: 48,
      height: 48,
      child: ElevatedButton(
        key: key,
        onPressed: () {
          HapticFeedback.mediumImpact();
          _sendClick(button);
        },
        style: ElevatedButton.styleFrom(
          backgroundColor: _surface,
          foregroundColor: _text,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(color: _border),
          ),
          padding: EdgeInsets.zero,
          elevation: 0,
        ),
        child: Text(label),
      ),
    );
  }
}
