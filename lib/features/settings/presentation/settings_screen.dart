import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../app/theme_mode_controller.dart';
import '../../../core/theme/design_tokens.dart';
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
        body: _settings == null
            ? const Center(child: CircularProgressIndicator())
            : SafeArea(
                child: ListView(
                    padding: AppLayout.pagePadding(context, bottom: 36),
                    children: [
                    Row(children: [
                      Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                              color: Theme.of(context)
                                  .colorScheme
                                  .secondaryContainer,
                              borderRadius: BorderRadius.circular(15)),
                          child: Icon(Icons.tune_rounded,
                              color: Theme.of(context).colorScheme.secondary)),
                      const SizedBox(width: 12),
                      Text('Settings',
                          style: Theme.of(context).textTheme.titleLarge)
                    ]),
                    const SizedBox(height: AppSpacing.xl),
                    Text('Make it yours', style: AppTypography.title),
                    const SizedBox(height: 6),
                    Text('Tune the experience and keep control of your data.',
                        style: Theme.of(context).textTheme.bodyLarge),
                    const SizedBox(height: AppSpacing.xl),
                    _header('Experience'),
                    Card(
                        clipBehavior: Clip.antiAlias,
                        child: Column(children: [
                          ListTile(
                            minTileHeight: 68,
                            leading: const Icon(Icons.palette_outlined),
                            title: const Text('Theme'),
                            trailing: DropdownButton<ThemeMode>(
                              value: ref.watch(themeModeProvider),
                              underline: const SizedBox.shrink(),
                              onChanged: (mode) {
                                if (mode != null) {
                                  ref
                                      .read(themeModeProvider.notifier)
                                      .setMode(mode);
                                }
                              },
                              items: ThemeMode.values
                                  .map((mode) => DropdownMenuItem(
                                      value: mode,
                                      child: Text(_title(mode.name))))
                                  .toList(),
                            ),
                          ),
                          const Divider(),
                          _toggle('Sound', Icons.volume_up_outlined, _sound,
                              (value) async {
                            setState(() => _sound = value);
                            await _settings!.setSoundEnabled(value);
                          }),
                          const Divider(),
                          _toggle('Haptics', Icons.vibration_rounded, _haptics,
                              (value) async {
                            setState(() => _haptics = value);
                            await _settings!.setHapticsEnabled(value);
                          }),
                          const Divider(),
                          _toggle(
                              'Reduced motion',
                              Icons.motion_photos_off_outlined,
                              _reducedMotion, (value) async {
                            setState(() => _reducedMotion = value);
                            await _settings!.setReducedMotion(value);
                          }),
                        ])),
                    const SizedBox(height: AppSpacing.lg),
                    _header('Your data'),
                    Card(
                        clipBehavior: Clip.antiAlias,
                        child: Column(children: [
                          _actionTile(
                              icon: Icons.data_object_rounded,
                              title: 'Export JSON',
                              subtitle: 'Complete structured local history',
                              onTap: () => _export(json: true)),
                          const Divider(),
                          _actionTile(
                              icon: Icons.table_chart_outlined,
                              title: 'Export CSV',
                              subtitle: 'One summary row per session',
                              onTap: () => _export(json: false)),
                          const Divider(),
                          _actionTile(
                              icon: Icons.restart_alt_rounded,
                              title: 'Reset tutorial',
                              subtitle: 'Show onboarding again',
                              onTap: _resetTutorial),
                          const Divider(),
                          _actionTile(
                              icon: Icons.delete_forever_rounded,
                              title: 'Delete all local data',
                              subtitle:
                                  'Permanently removes history and settings',
                              color: Theme.of(context).colorScheme.error,
                              onTap: _confirmDelete),
                        ])),
                    const SizedBox(height: AppSpacing.lg),
                    _header('About'),
                    Card(
                        child: Padding(
                            padding: const EdgeInsets.all(AppSpacing.lg),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('Privacy',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium),
                                  const SizedBox(height: 6),
                                  const Text(
                                      'History and optional daily context stay on this device. Sharing and export happen only when you choose them.'),
                                  const SizedBox(height: AppSpacing.lg),
                                  Text('A note on results',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium),
                                  const SizedBox(height: 6),
                                  const Text(
                                      'MindMetric tracks game performance. It does not measure IQ, diagnose a condition, or promise health or brain-training outcomes.'),
                                  const SizedBox(height: AppSpacing.lg),
                                  Row(children: [
                                    const Expanded(child: Text('Version')),
                                    Text('0.1.0',
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelLarge)
                                  ])
                                ])))
                  ])),
      );

  Widget _header(String title) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 24, 16, 4),
        child: Text(title, style: Theme.of(context).textTheme.titleMedium),
      );

  Widget _toggle(String title, IconData icon, bool value,
          ValueChanged<bool> onChanged) =>
      SwitchListTile(
          secondary: Icon(icon),
          title: Text(title),
          value: value,
          onChanged: onChanged);

  Widget _actionTile(
          {required IconData icon,
          required String title,
          required String subtitle,
          required VoidCallback onTap,
          Color? color}) =>
      ListTile(
          minTileHeight: 72,
          leading: Icon(icon, color: color),
          title: Text(title,
              style: color == null ? null : TextStyle(color: color)),
          subtitle: Text(subtitle),
          trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 16),
          onTap: onTap);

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
