import 'package:flutter/material.dart';
import 'package:remodeck/input/live_input_differ.dart';
import 'package:remodeck/models/message.dart';
import 'package:remodeck/l10n/messages.dart';
import 'package:remodeck/theme.dart';
import 'package:remodeck/widgets/key_accessory_bar.dart';

/// Live keyboard: whatever is typed on the iPhone keyboard goes to the Mac
/// right away (`text_input`), IME-safe, with a modifier / special-key bar.
///
/// Typed text is never logged.
///
/// Known v1 limitations:
/// - The field is reset to the sentinel after every commit. Under very fast
///   hardware-keyboard typing an IME update based on the pre-reset text can
///   cross the reset in flight (possible duplicate or lost key). Future fix:
///   a `DeltaTextInputClient` that consumes deltas instead of whole values.
/// - Dictation (marked-text streaming) behaviour is unverified on device.
/// - Hardware-keyboard arrows and cmd shortcuts are handled locally by
///   Flutter's text-editing shortcuts and are not forwarded to the Mac; use
///   the accessory bar for those.
class LiveKeyboard extends StatefulWidget {
  const LiveKeyboard({super.key, required this.onMessage});

  final ValueChanged<RemoDeckMessage> onMessage;

  @override
  State<LiveKeyboard> createState() => _LiveKeyboardState();
}

class _LiveKeyboardState extends State<LiveKeyboard> {
  final _differ = LiveInputDiffer();
  late final _controller = TextEditingController.fromValue(_differ.resetValue);
  final _focus = FocusNode(debugLabel: 'live_input');

  /// Armed one-shot modifiers.
  final _armed = <String>{};

  @override
  void initState() {
    super.initState();
    // A controller listener (not onChanged) also sees composing-only changes,
    // e.g. committing a conversion without changing the text.
    _controller.addListener(_onValue);
  }

  @override
  void dispose() {
    _controller.removeListener(_onValue);
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _onValue() {
    final value = _controller.value;
    final out = _differ.onChanged(value);
    if (_differ.needsReset(value)) {
      // Synchronous so the next IME update is based on the sentinel again.
      _controller.value = _differ.resetValue;
    }
    for (final o in out) {
      switch (o) {
        case TextOut(:final text):
          _sendText(text);
        case KeyOut(:final key):
          _sendKey(key);
      }
    }
  }

  List<String> _takeModifiers() {
    final mods = [
      for (final m in KeyAccessoryBar.modifiers)
        if (_armed.contains(m)) m,
    ];
    if (_armed.isNotEmpty) setState(_armed.clear);
    return mods;
  }

  void _sendKey(String key) {
    final mods = _takeModifiers();
    widget.onMessage(
      mods.isEmpty
          ? RemoDeckMessage.keyPress(key)
          : RemoDeckMessage.keyCombo([...mods, key]),
    );
  }

  void _sendText(String text) {
    if (_armed.isNotEmpty) {
      final key = usKey(text);
      final mods = _takeModifiers();
      if (key != null) {
        final keys = [
          for (final m in KeyAccessoryBar.modifiers)
            if (mods.contains(m) || (key.shift && m == 'shift')) m,
          key.name,
        ];
        widget.onMessage(RemoDeckMessage.keyCombo(keys));
        return;
      }
      // Not a US-ANSI key (Japanese, emoji, multi-char paste): the modifier
      // cannot apply, so it is dropped and the text is typed as-is.
    }
    widget.onMessage(RemoDeckMessage.textInput(text));
  }

  void _onModifier(String m) {
    setState(() => _armed.contains(m) ? _armed.remove(m) : _armed.add(m));
  }

  void _onSubmitted(String _) {
    _sendKey('enter');
    if (!_focus.hasFocus) _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final c = RemoDeckColors.of(context);
    final hint = AppLocalizations.of(context).liveKeyboardHint;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        KeyAccessoryBar(
          armed: _armed,
          onModifier: _onModifier,
          onKey: _sendKey,
        ),
        Container(
          height: 36,
          margin: const EdgeInsets.fromLTRB(8, 0, 8, 4),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: c.border),
          ),
          child: Stack(
            alignment: Alignment.centerLeft,
            children: [
              // Hidden while the IME shows marked text so the two never overlap.
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: _controller,
                builder:
                    (_, v, __) =>
                        v.composing.isValid && !v.composing.isCollapsed
                            ? const SizedBox.shrink()
                            : Padding(
                              key: const Key('live_hint'),
                              padding: const EdgeInsets.only(left: 6),
                              child: Text(
                                hint,
                                maxLines: 1,
                                softWrap: false,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: c.textDim,
                                  fontSize: 13,
                                ),
                              ),
                            ),
              ),
              TextField(
                key: const Key('live_input'),
                controller: _controller,
                focusNode: _focus,
                autofocus: true,
                maxLines: 1,
                keyboardType: TextInputType.text,
                textInputAction: TextInputAction.done,
                autocorrect: false,
                enableSuggestions: false,
                smartDashesType: SmartDashesType.disabled,
                smartQuotesType: SmartQuotesType.disabled,
                textCapitalization: TextCapitalization.none,
                enableInteractiveSelection: false,
                // Keep the keyboard up while the trackpad is used.
                onTapOutside: (_) {},
                // `done` (not `newline`) so iOS never inserts a stray newline;
                // the non-null onEditingComplete keeps focus after enter.
                onEditingComplete: () {},
                onSubmitted: _onSubmitted,
                style: TextStyle(color: c.text, fontSize: 15),
                cursorColor: c.primary,
                decoration: const InputDecoration.collapsed(hintText: null),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// A US-ANSI physical key (PROTOCOL §6.3) and whether shift is needed.
typedef UsKey = ({String name, bool shift});

final _alnum = RegExp(r'^[a-z0-9]$');

/// Unshifted US-ANSI symbol keys (PROTOCOL §6.3), backslash included.
const _unshifted = {'`', '-', '=', '[', ']', r'\', ';', "'", ',', '.', '/'};

const _shifted = <String, String>{
  '~': '`',
  '!': '1',
  '@': '2',
  '#': '3',
  r'$': '4',
  '%': '5',
  '^': '6',
  '&': '7',
  '*': '8',
  '(': '9',
  ')': '0',
  '_': '-',
  '+': '=',
  '{': '[',
  '}': ']',
  '|': r'\',
  ':': ';',
  '"': "'",
  '<': ',',
  '>': '.',
  '?': '/',
};

/// Maps one typed character to the US-ANSI key that types it, for use with
/// armed modifiers. Letters are sent lowercase without shift (iOS
/// auto-capitalisation must not turn ⌘C into ⌘⇧C); shifted ASCII symbols map
/// to shift + their base key; anything else returns null.
UsKey? usKey(String ch) {
  if (ch.length != 1) return null;
  if (ch == ' ') return (name: 'space', shift: false);
  final lower = ch.toLowerCase();
  if (_unshifted.contains(lower) || _alnum.hasMatch(lower)) {
    return (name: lower, shift: false);
  }
  final base = _shifted[ch];
  return base == null ? null : (name: base, shift: true);
}
