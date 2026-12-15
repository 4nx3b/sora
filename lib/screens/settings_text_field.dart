/// A plain text field for credentials and one-line settings, the way the
/// search field is built (no Material, the design system's own look).
library;

import 'package:flutter/services.dart' show TextInputAction;
import 'package:flutter/widgets.dart';

import '../design/theme.dart';
import '../design/tokens.dart';

class SettingsTextField extends StatefulWidget {
  const SettingsTextField({
    super.key,
    required this.value,
    required this.onChanged,
    required this.semanticLabel,
    this.obscure = false,
    this.hint,
  });

  final String value;
  final ValueChanged<String> onChanged;
  final String semanticLabel;
  final bool obscure;
  final String? hint;

  @override
  State<SettingsTextField> createState() => _SettingsTextFieldState();
}

class _SettingsTextFieldState extends State<SettingsTextField> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.value);
  late final FocusNode _focus = FocusNode();
  bool _touched = false;

  @override
  void didUpdateWidget(SettingsTextField old) {
    super.didUpdateWidget(old);
    // An outside change wins only while the field is untouched, so typing is
    // never undone by the settings rebuilding it.
    if (!_touched && old.value != widget.value && widget.value != _controller.text) {
      _controller.text = widget.value;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final c = theme.colors;
    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: Space.x4),
      decoration: BoxDecoration(
        color: c.surfaceRaised,
        borderRadius: Radii.smAll,
        border: Border.all(color: c.borderStrong),
      ),
      child: EditableText(
        controller: _controller,
        focusNode: _focus,
        onChanged: (text) {
          _touched = true;
          widget.onChanged(text);
        },
        style: theme.type.sm,
        cursorColor: c.accent,
        backgroundCursorColor: c.border,
        selectionColor: c.accentWash,
        textInputAction: TextInputAction.done,
        obscureText: widget.obscure,
        keyboardType: TextInputType.text,
      ),
    );
  }
}
