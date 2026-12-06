import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'pages/account_management_page.dart';
import 'pages/home_page.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  static const _profileKey = 'accountProfile';
  late final _preferences = SharedPreferences.getInstance();
  late final _storedProfile = _loadProfile();
  AccountProfile? _savedProfile;

  Future<AccountProfile?> _loadProfile() async {
    final raw = (await _preferences).getString(_profileKey);
    if (raw == null) return null;
    final data = jsonDecode(raw) as Map<String, dynamic>;
    final photo = data['photo'] as String?;
    return (
      name: data['name'] as String,
      photo: photo == null ? null : base64Decode(photo),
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
      }),
    );
    if (!saved) throw StateError('Could not save profile');
    if (mounted) setState(() => _savedProfile = value);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'MMS',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF176653)),
        scaffoldBackgroundColor: const Color(0xFFF5F7F3),
      ),
      home: FutureBuilder<AccountProfile?>(
        future: _storedProfile,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          }
          final profile = _savedProfile ?? snapshot.data;
          if (profile == null) {
            return AccountManagementPage(onSave: _saveProfile);
          }
          return HomePage(
            onAccountSettings: () => Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (settingsContext) => AccountManagementPage(
                  profile: profile,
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
          );
        },
      ),
    );
  }
}
