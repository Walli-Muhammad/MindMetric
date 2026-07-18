import 'package:flutter/material.dart';

import '../theme/design_tokens.dart';

/// Primary call-to-action button with an accessible minimum touch target.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton(
      {required this.label, required this.onPressed, super.key});
  final String label;
  final VoidCallback? onPressed;
  @override
  Widget build(BuildContext context) => SizedBox(
      width: double.infinity,
      height: 52,
      child: FilledButton(
          onPressed: onPressed,
          style: FilledButton.styleFrom(
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.button))),
          child: Text(label)));
}

/// Secondary action button for lower-emphasis navigation.
class SecondaryButton extends StatelessWidget {
  const SecondaryButton(
      {required this.label, required this.onPressed, super.key});
  final String label;
  final VoidCallback? onPressed;
  @override
  Widget build(BuildContext context) => SizedBox(
      width: double.infinity,
      height: 52,
      child: OutlinedButton(
          onPressed: onPressed,
          style: OutlinedButton.styleFrom(
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.button))),
          child: Text(label)));
}
