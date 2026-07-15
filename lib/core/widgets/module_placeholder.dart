import 'package:flutter/material.dart';

/// A lightweight placeholder for a feature that has not been implemented yet.
class ModulePlaceholder extends StatelessWidget {
  const ModulePlaceholder(
      {required this.title, required this.description, super.key});
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(title)),
        body: Center(
            child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(description, textAlign: TextAlign.center))),
      );
}
