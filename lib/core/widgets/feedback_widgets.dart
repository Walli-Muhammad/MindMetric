import 'package:flutter/material.dart';

class EmptyState extends StatelessWidget {
  const EmptyState({required this.message, super.key});
  final String message;
  @override
  Widget build(BuildContext context) => Text(message);
}

class LoadingState extends StatelessWidget {
  const LoadingState({super.key});
  @override
  Widget build(BuildContext context) =>
      const Center(child: CircularProgressIndicator());
}

class ErrorState extends StatelessWidget {
  const ErrorState({required this.message, super.key});
  final String message;
  @override
  Widget build(BuildContext context) => Text(message);
}

class ResultBadge extends StatelessWidget {
  const ResultBadge({required this.label, super.key});
  final String label;
  @override
  Widget build(BuildContext context) => Chip(label: Text(label));
}
