import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

typedef AccountProfile = ({String name, Uint8List? photo});

class AccountManagementPage extends StatefulWidget {
  const AccountManagementPage({super.key, this.profile, required this.onSave});

  final AccountProfile? profile;
  final Future<void> Function(AccountProfile?) onSave;

  @override
  State<AccountManagementPage> createState() => _AccountManagementPageState();
}

class _AccountManagementPageState extends State<AccountManagementPage> {
  late final _name = TextEditingController(text: widget.profile?.name);
  late Uint8List? _photo = widget.profile?.photo;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _choosePhotoSource() async {
    final supportsCamera =
        !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
    if (!supportsCamera) {
      await _pickPhoto(ImageSource.gallery);
      return;
    }

    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from gallery'),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
          ],
        ),
      ),
    );
    if (mounted && source != null) await _pickPhoto(source);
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
    } catch (_) {
      _showError('Could not save your profile. Try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final isSetup = widget.profile == null;
    final photo = _photo;
    return Scaffold(
      appBar: AppBar(
        title: Text(isSetup ? 'Set up your profile' : 'Account settings'),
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
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _choosePhotoSource,
                    icon: const Icon(Icons.add_a_photo_outlined),
                    label: Text(photo == null ? 'Add photo' : 'Change photo'),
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
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: _busy
                        ? null
                        : () => _save((name: _name.text.trim(), photo: _photo)),
                    child: Text(isSetup ? 'Continue' : 'Save changes'),
                  ),
                  if (isSetup)
                    TextButton(
                      onPressed: _busy ? null : () => _save(null),
                      child: const Text('Skip for now'),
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
