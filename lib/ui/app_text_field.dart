import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';

/// A [GlassTextField] you can tap anywhere on.
///
/// On its own, only the line of text inside the glass responds to taps (about
/// 19 points tall). Taps on the padding around it are ignored, or close the
/// keyboard if the field is in use. Here the whole field is the target, and
/// [showClearButton] adds a clear button with a full-size one.
class AppTextField extends HookWidget {
  const AppTextField({
    required this.controller,
    this.placeholder,
    this.prefixIcon,
    this.showClearButton = true,
    this.autofocus = false,
    this.keyboardType,
    this.textInputAction,
    this.inputFormatters,
    this.onSubmitted,
    this.textStyle,
    this.placeholderStyle,
    this.borderRadius = height / 2,
    this.settings,
    super.key,
  });

  static const double height = 52;

  /// Apple's minimum is 44, Android's is 48.
  static const double _clearButtonWidth = 48;

  final TextEditingController controller;
  final String? placeholder;
  final IconData? prefixIcon;
  final bool showClearButton;
  final bool autofocus;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final List<TextInputFormatter>? inputFormatters;
  final ValueChanged<String>? onSubmitted;
  final TextStyle? textStyle;
  final TextStyle? placeholderStyle;
  final double borderRadius;
  final LiquidGlassSettings? settings;

  @override
  Widget build(BuildContext context) {
    final focusNode = useFocusNode();
    final hasText = useListenableSelector(
      controller,
      () => controller.text.isNotEmpty,
    );
    final showClear = showClearButton && hasText;

    void focus() {
      if (focusNode.hasFocus) {
        // Already focused, but the keyboard may have been dismissed.
        SystemChannels.textInput.invokeMethod<void>('TextInput.show');
      } else {
        focusNode.requestFocus();
      }
    }

    // The tap region makes the padding count as part of the field, so tapping
    // it doesn't close the keyboard.
    return TextFieldTapRegion(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: focus,
        child: GlassTextField(
          controller: controller,
          focusNode: focusNode,
          placeholder: placeholder,
          prefixIcon: prefixIcon == null
              ? null
              : Icon(prefixIcon, size: 22, color: textStyle?.color),
          suffixIcon: showClear
              ? Semantics(
                  button: true,
                  label: 'Clear text',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      controller.clear();
                      focus();
                    },
                    child: SizedBox(
                      width: _clearButtonWidth,
                      height: height,
                      child: Icon(
                        Icons.cancel,
                        size: 22,
                        color: textStyle?.color?.withValues(alpha: 0.6),
                      ),
                    ),
                  ),
                )
              : null,
          autofocus: autofocus,
          keyboardType: keyboardType,
          textInputAction: textInputAction,
          inputFormatters: inputFormatters,
          onSubmitted: onSubmitted,
          textStyle: textStyle,
          placeholderStyle: placeholderStyle,
          height: height,
          iconSpacing: 8,
          padding: EdgeInsets.only(left: 16, right: showClear ? 0 : 16),
          shape: LiquidRoundedRectangle(borderRadius: borderRadius),
          settings: settings,
        ),
      ),
    );
  }
}
