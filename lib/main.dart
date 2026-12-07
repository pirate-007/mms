import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'database/ledger_database.dart';
import 'pages/account_management_page.dart';
import 'pages/home_page.dart';

typedef _ProfileState = ({AccountProfile profile, bool skipped});

void main() {
  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({super.key, this.openLedger = LedgerDatabase.open});

  final Future<LedgerDatabase> Function() openLedger;

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  static const _profileKey = 'accountProfile';
  static const _reminderSnoozedUntilKey = 'profileReminderSnoozedUntil';
  late final _preferences = SharedPreferences.getInstance();
  late final _storedProfile = _loadProfile();
  _ProfileState? _savedProfile;
  late final _storedReminderDeadline = _loadReminderDeadline();
  int? _reminderDeadline;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: () => setState(() {}));
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<int> _loadReminderDeadline() async =>
      (await _preferences).getInt(_reminderSnoozedUntilKey) ?? 0;

  Future<void> _snoozeProfileReminder() async {
    final deadline = DateTime.now()
        .add(const Duration(hours: 24))
        .millisecondsSinceEpoch;
    final saved = await (await _preferences).setInt(
      _reminderSnoozedUntilKey,
      deadline,
    );
    if (!saved) throw StateError('Could not snooze profile reminder');
    if (mounted) setState(() => _reminderDeadline = deadline);
  }

  Future<_ProfileState?> _loadProfile() async {
    final raw = (await _preferences).getString(_profileKey);
    if (raw == null) return null;
    final data = jsonDecode(raw) as Map<String, dynamic>;
    final name = data['name'] as String;
    final photo = data['photo'] as String?;
    return (
      profile: (name: name, photo: photo == null ? null : base64Decode(photo)),
      skipped: data['skipped'] as bool? ?? (name.isEmpty && photo == null),
    );
  }

  Future<void> _saveProfile(AccountProfile? profile) async {
    final value = profile ?? (name: '', photo: null);
    final photo = value.photo;
    final saved = await (await _preferences).setString(
      _profileKey,
      jsonEncode({
        'name': value.name,
        'photo': photo == null ? null : base64Encode(photo),
        'skipped': profile == null,
      }),
    );
    if (!saved) throw StateError('Could not save profile');
    if (mounted) {
      setState(
        () => _savedProfile = (profile: value, skipped: profile == null),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Outpost01: Expense Tracker',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF176653)),
        scaffoldBackgroundColor: const Color(0xFFF5F7F3),
      ),
      home: FutureBuilder<_ProfileState?>(
        future: _storedProfile,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          }
          final state = _savedProfile ?? snapshot.data;
          if (state == null) {
            return AccountManagementPage(
              onSave: _saveProfile,
              openLedger: widget.openLedger,
            );
          }
          final profile = state.profile;
          return FutureBuilder<int>(
            future: _storedReminderDeadline,
            builder: (context, reminder) => HomePage(
              profilePhoto: profile.photo,
              openLedger: widget.openLedger,
              showProfileReminder:
                  state.skipped &&
                  (_reminderDeadline ?? reminder.data ?? 0) <=
                      DateTime.now().millisecondsSinceEpoch &&
                  reminder.hasData,
              onSnoozeProfileReminder: _snoozeProfileReminder,
              onAccountSettings: () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) => AccountManagementPage(
                    profile: profile,
                    onSave: _saveProfile,
                    openLedger: widget.openLedger,
                  ),
                ),
              ),
              onCompleteProfile: () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (settingsContext) => AccountManagementPage(
                    profile: profile,
                    startEditing: true,
                    openLedger: widget.openLedger,
                    onSave: (value) async {
                      await _saveProfile(value);
                      if (settingsContext.mounted &&
                          ModalRoute.of(settingsContext)?.isCurrent == true) {
                        Navigator.of(settingsContext).pop();
                      }
                    },
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
