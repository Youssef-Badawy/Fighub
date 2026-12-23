import 'package:flutter/material.dart';

import 'app_localizations.dart';
import 'app_settings.dart';

class SettingsPage extends StatefulWidget {
  final AppSettings settings;
  final VoidCallback? onOpenAccount;

  const SettingsPage({
    super.key,
    required this.settings,
    this.onOpenAccount,
  });

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  bool notificationsEnabled = true;

  AppLocalizations get l10n => AppLocalizations.of(context);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.settings),
      ),
      body: ListView(
        children: [
          const SizedBox(height: 8),

          _sectionTitle(l10n.language),

          ListTile(
            leading: const Icon(Icons.language),
            title: Text(l10n.language),
            subtitle: Text(
              widget.settings.isArabic
                  ? l10n.arabic
                  : l10n.english,
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: _showLanguageDialog,
          ),

          const Divider(),

          _sectionTitle(l10n.notifications),

          SwitchListTile(
            secondary: const Icon(Icons.notifications_outlined),
            title: Text(l10n.notifications),
            subtitle: Text(
              widget.settings.isArabic
                  ? 'التحكم في إشعارات التطبيق'
                  : 'Control app notifications',
            ),
            value: notificationsEnabled,
            onChanged: (value) {
              setState(() {
                notificationsEnabled = value;
              });
            },
          ),

          const Divider(),

          _sectionTitle(l10n.account),

          ListTile(
            leading: const Icon(Icons.person_outline),
            title: Text(l10n.account),
            subtitle: Text(
              widget.settings.isArabic
                  ? 'إدارة بيانات الحساب'
                  : 'Manage your account information',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: widget.onOpenAccount ?? () {
              _showInfo(widget.settings.isArabic ? 'إدارة الحساب' : 'Account management');
            },
          ),

          const Divider(),

          _sectionTitle(l10n.darkMode),

          SwitchListTile(
            secondary: Icon(
              widget.settings.isDarkMode
                  ? Icons.dark_mode
                  : Icons.light_mode_outlined,
            ),
            title: Text(l10n.darkMode),
            subtitle: Text(
              widget.settings.isArabic
                  ? 'تفعيل الوضع الداكن للتطبيق'
                  : 'Enable dark mode for the app',
            ),
            value: widget.settings.isDarkMode,
            onChanged: (value) async {
              await widget.settings.setDarkMode(value);

              if (!mounted) return;
              _showInfo(
                value
                    ? (widget.settings.isArabic
                        ? 'تم تفعيل الوضع الداكن.'
                        : 'Dark mode enabled.')
                    : (widget.settings.isArabic
                        ? 'تم إيقاف الوضع الداكن.'
                        : 'Dark mode disabled.'),
              );
            },
          ),

          const Divider(),

          _sectionTitle((widget.settings.isArabic ? 'عن التطبيق' : 'About T-Shirt Art')),

          ListTile(
            leading: const Icon(Icons.info_outline),
            title: Text((widget.settings.isArabic ? 'عن التطبيق' : 'About T-Shirt Art')),
            subtitle: const Text('T-Shirt Art - Print Your Idea'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              _showAboutDialog();
            },
          ),

          const SizedBox(height: 24),

          Center(
            child: Text(
              'T-Shirt Art',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
          ),

          const SizedBox(height: 8),

          Center(
            child: Text(
              'Version 1.0.0',
              style: TextStyle(
                color: Theme.of(context).textTheme.bodySmall?.color,
              ),
            ),
          ),

          const SizedBox(height: 32),
        ],
      ),
    );
  }

  Widget _sectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.bold,
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
    );
  }

  Future<void> _showLanguageDialog() async {
    final selectedLanguage =
        widget.settings.isArabic ? 'ar' : 'en';

    await showDialog<void>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(l10n.language),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: Icon(
                  selectedLanguage == 'en'
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                ),
                title: Text(l10n.english),
                onTap: () async {
                  Navigator.pop(context);
                  await widget.settings.setLanguage('en');
                },
              ),
              ListTile(
                leading: Icon(
                  selectedLanguage == 'ar'
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                ),
                title: Text(l10n.arabic),
                onTap: () async {
                  Navigator.pop(context);
                  await widget.settings.setLanguage('ar');
                },
              ),
            ],
          ),
        );
      },
    );
  }

  void _showInfo(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
      ),
    );
  }

  void _showAboutDialog() {
    showDialog<void>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text((widget.settings.isArabic ? 'عن التطبيق' : 'About T-Shirt Art')),
          content: Text(
            widget.settings.isArabic
                ? 'T-Shirt Art تطبيق متخصص في الطباعة والتصميمات والهدايا.'
                : 'T-Shirt Art is your place for custom printing, designs, and gifts.',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(context);
              },
              child: Text(l10n.close),
            ),
          ],
        );
      },
    );
  }
}