import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../app/theme_mode_controller.dart';
import '../../../database/local_database.dart';
import '../../../repositories/settings_repository.dart';
import '../../../repositories/sqlite_benchmark_repository.dart';
import '../application/local_data_export_service.dart';

/// Local preferences, privacy controls, export, and data deletion.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  SettingsRepository? _settings;
  bool _sound = true, _haptics = true, _reducedMotion = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final settings = SettingsRepository(await SharedPreferences.getInstance());
    if (!mounted) return;
    setState(() {
      _settings = settings;
      _sound = settings.soundEnabled;
      _haptics = settings.hapticsEnabled;
      _reducedMotion = settings.reducedMotion;
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Settings')),
        body: _settings == null
            ? const Center(child: CircularProgressIndicator())
            : ListView(padding: const EdgeInsets.only(bottom: 32), children: [
                _header('Appearance'),
                ListTile(
                  title: const Text('Theme'),
                  trailing: DropdownButton<ThemeMode>(
                    value: ref.watch(themeModeProvider),
                    onChanged: (mode) {
                      if (mode != null) {
                        ref.read(themeModeProvider.notifier).setMode(mode);
                      }
                    },
                    items: ThemeMode.values
                        .map((mode) => DropdownMenuItem(
                            value: mode, child: Text(_title(mode.name))))
                        .toList(),
                  ),
                ),
                _toggle('Sound', _sound, (value) async {
                  setState(() => _sound = value);
                  await _settings!.setSoundEnabled(value);
                }),
                _toggle('Haptics', _haptics, (value) async {
                  setState(() => _haptics = value);
                  await _settings!.setHapticsEnabled(value);
                }),
                _toggle('Reduced motion', _reducedMotion, (value) async {
                  setState(() => _reducedMotion = value);
                  await _settings!.setReducedMotion(value);
                }),
                _header('Your data'),
                ListTile(
                  leading: const Icon(Icons.data_object),
                  title: const Text('Export JSON'),
                  subtitle: const Text('Complete structured local history'),
                  onTap: () => _export(json: true),
                ),
                ListTile(
                  leading: const Icon(Icons.table_chart_outlined),
                  title: const Text('Export CSV'),
                  subtitle: const Text('One summary row per session'),
                  onTap: () => _export(json: false),
                ),
                ListTile(
                    leading: const Icon(Icons.restart_alt),
                    title: const Text('Reset tutorial'),
                    onTap: _resetTutorial),
                ListTile(
                  leading: Icon(Icons.delete_forever,
                      color: Theme.of(context).colorScheme.error),
                  title: const Text('Delete all local data'),
                  subtitle:
                      const Text('Permanently removes history and settings'),
                  onTap: _confirmDelete,
                ),
                _header('About'),
                const ListTile(
                  title: Text('Privacy'),
                  subtitle: Text(
                      'History and optional daily context stay on this device. Sharing and export happen only when you choose them.'),
                ),
                const ListTile(
                  title: Text('Disclaimer'),
                  subtitle: Text(
                      'MindMetric tracks game performance. It does not measure IQ, diagnose a condition, or promise health or brain-training outcomes.'),
                ),
                const ListTile(title: Text('Version'), trailing: Text('0.1.0')),
              ]),
      );

  Widget _header(String title) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 24, 16, 4),
        child: Text(title, style: Theme.of(context).textTheme.titleMedium),
      );

  Widget _toggle(String title, bool value, ValueChanged<bool> onChanged) =>
      SwitchListTile(title: Text(title), value: value, onChanged: onChanged);

  Future<void> _export({required bool json}) async {
    final service =
        LocalDataExportService(SqliteBenchmarkRepository(LocalDatabase()));
    final content = json ? await service.buildJson() : await service.buildCsv();
    final extension = json ? 'json' : 'csv';
    await SharePlus.instance.share(ShareParams(
      files: [
        XFile.fromData(utf8.encode(content),
            mimeType: json ? 'application/json' : 'text/csv')
      ],
      fileNameOverrides: ['mindmetric-export.$extension'],
      text: 'MindMetric local data export',
    ));
  }

  Future<void> _resetTutorial() async {
    await _settings!.setOnboardingComplete(false);
    if (mounted) context.go('/onboarding');
  }

  Future<void> _confirmDelete() async {
    final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Delete all local data?'),
            content: const Text(
                'This permanently removes benchmark history, Daily Circuits, optional context, and preferences. This cannot be undone.'),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Cancel')),
              FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Delete everything')),
            ],
          ),
        ) ??
        false;
    if (!confirmed) return;
    await SqliteBenchmarkRepository(LocalDatabase()).deleteAllData();
    await _settings!.deleteAllSettings();
    if (mounted) context.go('/onboarding');
  }

  static String _title(String value) =>
      value[0].toUpperCase() + value.substring(1);
}
