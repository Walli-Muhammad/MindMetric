import 'package:flutter/material.dart';

import '../../../database/local_models.dart';

class DailyContextSheet extends StatefulWidget {
  const DailyContextSheet({this.initial, super.key});
  final SelfReportContext? initial;
  @override
  State<DailyContextSheet> createState() => _DailyContextSheetState();
}

class _DailyContextSheetState extends State<DailyContextSheet> {
  final _sleep = TextEditingController();
  final _note = TextEditingController();
  String? _caffeine, _mood;
  bool _exercise = false;
  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    if (initial?.sleepDurationHours != null) {
      _sleep.text = initial!.sleepDurationHours.toString();
    }
    _note.text = initial?.note ?? '';
    _caffeine = initial?.caffeineCategory;
    _mood = initial?.moodCategory;
    _exercise = initial?.exercise ?? false;
  }

  @override
  void dispose() {
    _sleep.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
      padding: EdgeInsets.fromLTRB(
          24, 24, 24, MediaQuery.viewInsetsOf(context).bottom + 24),
      child: ListView(shrinkWrap: true, children: [
        Text('Optional daily context',
            style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 8),
        const Text(
            'This context is for your own comparisons and is not interpreted medically.'),
        const SizedBox(height: 16),
        TextField(
            controller: _sleep,
            keyboardType: TextInputType.number,
            decoration:
                const InputDecoration(labelText: 'Sleep duration (hours)')),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
            initialValue: _caffeine,
            decoration: const InputDecoration(labelText: 'Caffeine'),
            items: const [
              DropdownMenuItem(value: 'none', child: Text('None')),
              DropdownMenuItem(value: 'low', child: Text('Low')),
              DropdownMenuItem(value: 'moderate', child: Text('Moderate')),
              DropdownMenuItem(value: 'high', child: Text('High'))
            ],
            onChanged: (value) => _caffeine = value),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
            initialValue: _mood,
            decoration: const InputDecoration(labelText: 'Mood'),
            items: const [
              DropdownMenuItem(value: 'low', child: Text('Low')),
              DropdownMenuItem(value: 'neutral', child: Text('Neutral')),
              DropdownMenuItem(value: 'good', child: Text('Good'))
            ],
            onChanged: (value) => _mood = value),
        SwitchListTile(
            value: _exercise,
            onChanged: (value) => setState(() => _exercise = value),
            title: const Text('Exercised today')),
        TextField(
            controller: _note,
            maxLength: 200,
            decoration: const InputDecoration(labelText: 'Optional note')),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
              child: TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Skip for today'))),
          const SizedBox(width: 12),
          Expanded(
              child: FilledButton(
                  onPressed: () => Navigator.pop(
                      context,
                      SelfReportContext(
                          sleepDurationHours: double.tryParse(_sleep.text),
                          caffeineCategory: _caffeine,
                          moodCategory: _mood,
                          exercise: _exercise,
                          note: _note.text.trim().isEmpty
                              ? null
                              : _note.text.trim())),
                  child: const Text('Save context')))
        ])
      ]));
}
