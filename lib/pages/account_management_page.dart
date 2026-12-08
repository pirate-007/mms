import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import '../database/ledger_database.dart';
import 'category_management_page.dart';

typedef AccountProfile = ({String name, Uint8List? photo});

class AccountManagementPage extends StatefulWidget {
  const AccountManagementPage({
    super.key,
    this.profile,
    this.startEditing = false,
    required this.onSave,
    required this.openLedger,
  });

  final AccountProfile? profile;
  final bool startEditing;
  final Future<void> Function(AccountProfile?) onSave;
  final Future<LedgerDatabase> Function() openLedger;

  @override
  State<AccountManagementPage> createState() => _AccountManagementPageState();
}

class _AccountManagementPageState extends State<AccountManagementPage> {
  static final _privacyPolicyUrl = Uri.https(
    'pirate-007.github.io',
    '/mms/privacy.html',
  );

  late final _name = TextEditingController(text: widget.profile?.name);
  late Uint8List? _photo = widget.profile?.photo;
  late AccountProfile? _savedProfile = widget.profile;
  late bool _editing = widget.profile == null || widget.startEditing;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto(ImageSource source) async {
    setState(() => _busy = true);
    try {
      final file = await ImagePicker().pickImage(source: source);
      if (file == null || !mounted) return;
      final buffer = await ui.ImmutableBuffer.fromUint8List(
        await file.readAsBytes(),
      );
      final image = await PaintingBinding.instance
          .instantiateImageCodecWithSize(
            buffer,
            getTargetSize: (width, height) => width >= height
                ? const ui.TargetImageSize(width: 256)
                : const ui.TargetImageSize(height: 256),
          );
      try {
        final frame = await image.getNextFrame();
        try {
          final bytes = await frame.image.toByteData(
            format: ui.ImageByteFormat.png,
          );
          if (bytes == null) throw StateError('Could not encode photo');
          if (mounted) setState(() => _photo = bytes.buffer.asUint8List());
        } finally {
          frame.image.dispose();
        }
      } finally {
        image.dispose();
      }
    } catch (_) {
      _showError(
        source == ImageSource.camera
            ? 'Could not take a photo. Check camera access or use the gallery.'
            : 'Could not open a gallery photo. Try again.',
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save(AccountProfile? profile) async {
    setState(() => _busy = true);
    try {
      await widget.onSave(profile);
      if (mounted && widget.profile != null) {
        setState(() {
          _savedProfile = profile;
          _editing = false;
        });
      }
    } catch (_) {
      _showError('Could not save your profile. Try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _cancelEdit() {
    final profile = _savedProfile!;
    setState(() {
      _name.text = profile.name;
      _photo = profile.photo;
      _editing = false;
    });
  }

  Future<void> _openPrivacyPolicy() async {
    try {
      if (await launchUrl(
        _privacyPolicyUrl,
        mode: LaunchMode.externalApplication,
      )) {
        return;
      }
    } on Exception {
      // A platform launch error uses the same message as a failed launch.
    }
    _showError('Could not open the Privacy Policy in your browser.');
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final isSetup = widget.profile == null;
    final photo = _editing ? _photo : _savedProfile?.photo;
    final savedName = _savedProfile?.name ?? '';
    final supportsCamera =
        !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Account Management'),
        actions: [
          if (isSetup)
            TextButton(
              onPressed: _busy ? null : () => _save(null),
              child: const Text('Skip for now'),
            ),
          if (!_editing)
            TextButton(
              onPressed: () => setState(() => _editing = true),
              child: const Text('Edit'),
            ),
          if (_editing && !isSetup && !widget.startEditing)
            TextButton(
              onPressed: _busy ? null : _cancelEdit,
              child: const Text('Cancel'),
            ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: CircleAvatar(
                      radius: 48,
                      backgroundImage: photo == null
                          ? null
                          : MemoryImage(photo),
                      child: photo == null
                          ? const Icon(Icons.person_outline, size: 48)
                          : null,
                    ),
                  ),
                  if (!_editing) ...[
                    const SizedBox(height: 16),
                    Text(
                      savedName.isEmpty ? 'No name added' : savedName,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 24),
                    ListTile(
                      leading: const Icon(Icons.category_outlined),
                      title: const Text('Manage Category'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push<void>(
                        MaterialPageRoute(
                          builder: (_) => CategoryManagementPage(
                            openLedger: widget.openLedger,
                          ),
                        ),
                      ),
                    ),
                  ],
                  if (_editing) ...[
                    const SizedBox(height: 12),
                    OverflowBar(
                      alignment: MainAxisAlignment.center,
                      overflowAlignment: OverflowBarAlignment.center,
                      spacing: 12,
                      overflowSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: _busy
                              ? null
                              : () => _pickPhoto(ImageSource.gallery),
                          icon: const Icon(Icons.photo_library_outlined),
                          label: const Text('Gallery'),
                        ),
                        if (supportsCamera)
                          OutlinedButton.icon(
                            onPressed: _busy
                                ? null
                                : () => _pickPhoto(ImageSource.camera),
                            icon: const Icon(Icons.photo_camera_outlined),
                            label: const Text('Camera'),
                          ),
                      ],
                    ),
                    if (photo != null)
                      TextButton(
                        onPressed: _busy
                            ? null
                            : () => setState(() => _photo = null),
                        child: const Text('Remove photo'),
                      ),
                    const SizedBox(height: 24),
                    TextField(
                      controller: _name,
                      enabled: !_busy,
                      textCapitalization: TextCapitalization.words,
                      autofillHints: const [AutofillHints.name],
                      maxLength: 60,
                      decoration: const InputDecoration(
                        labelText: 'Name (optional)',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.all(Radius.circular(16)),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: _busy
                          ? null
                          : () =>
                                _save((name: _name.text.trim(), photo: _photo)),
                      child: Text(isSetup ? 'Continue' : 'Save changes'),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Center(
                    child: TextButton(
                      onPressed: _openPrivacyPolicy,
                      child: const Text('Privacy Policy'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
