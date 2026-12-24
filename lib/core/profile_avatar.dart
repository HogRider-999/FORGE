import 'dart:convert';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../infrastructure/forge_database.dart';
import 'forge_components.dart';

/// Preference key holding the profile picture as base64 image bytes.
/// Stored in the preferences table so it works on Android and Web alike
/// and travels with the portable backup.
const profilePicKey = 'profile_pic_base64';

/// Circular avatar showing the user's profile picture, or a person icon
/// when none is set. Tapping opens a menu to change or remove the picture.
class ProfileAvatar extends StatefulWidget {
  const ProfileAvatar({
    super.key,
    required this.database,
    this.radius = 22,
    this.onChanged,
  });

  final ForgeDatabase database;
  final double radius;
  final VoidCallback? onChanged;

  @override
  State<ProfileAvatar> createState() => _ProfileAvatarState();
}

class _ProfileAvatarState extends State<ProfileAvatar> {
  Future<void> _pick() async {
    try {
      final photo = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 512,
        maxHeight: 512,
        imageQuality: 85,
      );
      if (photo == null) return;
      final bytes = await photo.readAsBytes();
      widget.database.setPreference(profilePicKey, base64Encode(bytes));
      if (mounted) setState(() {});
      widget.onChanged?.call();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr(context, 'Could not load that picture.', '無法載入這張圖片。'),
            ),
          ),
        );
      }
    }
  }

  void _remove() {
    widget.database.setPreference(profilePicKey, '');
    setState(() {});
    widget.onChanged?.call();
  }

  Future<void> _menu() async {
    final hasPic = (widget.database.preference(profilePicKey) ?? '').isNotEmpty;
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: Text(tr(ctx, 'Choose profile picture', '選擇個人頭像')),
              onTap: () => Navigator.pop(ctx, 'pick'),
            ),
            if (hasPic)
              ListTile(
                leading: const Icon(Icons.delete_outline),
                title: Text(tr(ctx, 'Remove picture', '移除頭像')),
                onTap: () => Navigator.pop(ctx, 'remove'),
              ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (action == 'pick') await _pick();
    if (action == 'remove') _remove();
  }

  @override
  Widget build(BuildContext context) {
    final encoded = widget.database.preference(profilePicKey) ?? '';
    ImageProvider? image;
    if (encoded.isNotEmpty) {
      try {
        image = MemoryImage(base64Decode(encoded));
      } catch (_) {
        image = null;
      }
    }
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: tr(context, 'Profile picture', '個人頭像'),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: _menu,
        child: CircleAvatar(
          radius: widget.radius,
          backgroundColor: colors.primary.withValues(alpha: .16),
          foregroundColor: colors.primary,
          backgroundImage: image,
          child: image == null
              ? Icon(Icons.person_outline, size: widget.radius)
              : null,
        ),
      ),
    );
  }
}
