import 'package:flutter/material.dart';
import '../services/settings_service.dart';
import '../theme/app_theme.dart';

class SettingsPage extends StatelessWidget {
  final SettingsService settings;
  const SettingsPage({super.key, required this.settings});

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.getPalette(settings.theme);
    return Scaffold(
      backgroundColor: palette.bg,
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(padding: const EdgeInsets.all(18), children: [
        Text('Theme', style: TextStyle(color: palette.textSecondary)),
        const SizedBox(height: 10),
        Wrap(
            spacing: 8,
            children: AppTheme.allThemes
                .map((theme) => ChoiceChip(
                      label: Text(theme.name),
                      selected: settings.theme == theme.id,
                      onSelected: (_) => settings.setTheme(theme.id),
                    ))
                .toList()),
        const SizedBox(height: 24),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Font size'),
          subtitle: Slider(
            value: settings.fontSize.toDouble(),
            min: 11,
            max: 24,
            divisions: 13,
            label: '${settings.fontSize}px',
            onChanged: (value) => settings.setFontSize(value.round()),
          ),
          trailing: Text('${settings.fontSize}px'),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Autosave'),
          subtitle: const Text('Save edits after a short pause.'),
          value: settings.autosave,
          onChanged: settings.setAutosave,
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.privacy_tip_outlined),
          title: const Text('Privacy policy'),
          subtitle: const Text('How Kwil handles files and settings'),
          onTap: () => showDialog<void>(
            context: context,
            builder: (context) => AlertDialog(
              title: const Text('Privacy policy'),
              content: const SingleChildScrollView(
                child: Text(
                  'Kwil is an offline text editor. It does not create accounts, show ads, use analytics, or send editor content to a server.\n\n'
                  'Files are accessed only after you choose them or grant access to a folder using Android’s system picker. Open tab contents, editor preferences, and recent folder references are stored locally on this device so your editing session can be restored. Files you save are written to the location you select.\n\n'
                  'You can remove recent folders in the Files screen and revoke folder access in Android settings. Uninstalling Kwil removes its app data.\n\n'
                  'For privacy questions, use the developer contact email shown on the Kwil Google Play listing.',
                ),
              ),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Close'))
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        Text('Kwil · Offline text editor',
            style: TextStyle(color: palette.textSecondary)),
      ]),
    );
  }
}
