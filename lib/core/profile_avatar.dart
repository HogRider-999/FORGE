import 'dart:convert';
import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../infrastructure/forge_database.dart';
import 'forge_components.dart';

/// Preference key holding the profile picture as base64 image bytes.
/// Stored in the preferences table so it works on Android and Web alike
/// and travels with the portable backup.
const profilePicKey = 'profile_pic_base64';

/// Preference key holding the picture framing as JSON:
/// `{"dx": -1..1, "dy": -1..1, "scale": 1..3}` where dx/dy are offsets
/// relative to the avatar radius.
const profilePicTransformKey = 'profile_pic_transform';

class ProfilePicTransform {
  const ProfilePicTransform({this.dx = 0, this.dy = 0, this.scale = 1});

  final double dx;
  final double dy;
  final double scale;

  static const identity = ProfilePicTransform();

  ProfilePicTransform copyWith({double? dx, double? dy, double? scale}) =>
      ProfilePicTransform(
        dx: (dx ?? this.dx).clamp(-1.5, 1.5),
        dy: (dy ?? this.dy).clamp(-1.5, 1.5),
        scale: (scale ?? this.scale).clamp(1.0, 3.0),
      );

  String encode() => jsonEncode({'dx': dx, 'dy': dy, 'scale': scale});

  static ProfilePicTransform decode(String? raw) {
    if (raw == null || raw.isEmpty) return identity;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return ProfilePicTransform(
        dx: (map['dx'] as num? ?? 0).toDouble(),
        dy: (map['dy'] as num? ?? 0).toDouble(),
        scale: (map['scale'] as num? ?? 1).toDouble(),
      ).copyWith();
    } catch (_) {
      return identity;
    }
  }
}

ProfilePicTransform profilePicTransform(ForgeDatabase database) =>
    ProfilePicTransform.decode(database.preference(profilePicTransformKey));

/// The framed circular picture itself (no tap handling).
class ProfilePicView extends StatelessWidget {
  const ProfilePicView({
    super.key,
    required this.bytes,
    required this.transform,
    required this.radius,
  });

  final Uint8List bytes;
  final ProfilePicTransform transform;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final diameter = radius * 2;
    return ClipOval(
      child: SizedBox(
        width: diameter,
        height: diameter,
        child: Transform.translate(
          offset: Offset(transform.dx * radius, transform.dy * radius),
          child: Transform.scale(
            scale: transform.scale,
            child: Image.memory(
              bytes,
              width: diameter,
              height: diameter,
              // Decode near display size (× framing zoom) instead of the
              // full camera photo for a small circular avatar.
              cacheWidth:
                  (diameter *
                          transform.scale *
                          MediaQuery.devicePixelRatioOf(context))
                      .ceil(),
              fit: BoxFit.cover,
              gaplessPlayback: true,
            ),
          ),
        ),
      ),
    );
  }
}

/// Circular avatar showing the user's profile picture, or a person icon
/// when none is set. Tapping opens a menu to change, reposition, or
/// remove the picture. The saved framing applies everywhere this shows.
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
  Uint8List? get _bytes {
    final encoded = widget.database.preference(profilePicKey) ?? '';
    if (encoded.isEmpty) return null;
    try {
      return base64Decode(encoded);
    } catch (_) {
      return null;
    }
  }

  Future<void> _pick() async {
    try {
      final photo = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 88,
      );
      if (photo == null || !mounted) return;
      final bytes = await photo.readAsBytes();
      if (!mounted) return;
      // Frame the new picture before saving; cancelling keeps the old one.
      final transform = await showProfilePicEditor(
        context,
        bytes: bytes,
        initial: ProfilePicTransform.identity,
      );
      if (transform == null || !mounted) return;
      widget.database.setPreference(profilePicKey, base64Encode(bytes));
      widget.database.setPreference(profilePicTransformKey, transform.encode());
      setState(() {});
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

  Future<void> _adjust() async {
    final bytes = _bytes;
    if (bytes == null) return;
    final transform = await showProfilePicEditor(
      context,
      bytes: bytes,
      initial: profilePicTransform(widget.database),
    );
    if (transform == null || !mounted) return;
    widget.database.setPreference(profilePicTransformKey, transform.encode());
    setState(() {});
    widget.onChanged?.call();
  }

  void _remove() {
    widget.database.setPreference(profilePicKey, '');
    widget.database.setPreference(profilePicTransformKey, '');
    setState(() {});
    widget.onChanged?.call();
  }

  Future<void> _menu() async {
    final hasPic = _bytes != null;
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
            if (hasPic) ...[
              ListTile(
                leading: const Icon(Icons.crop_outlined),
                title: Text(tr(ctx, 'Adjust position', '調整位置')),
                subtitle: Text(
                  tr(
                    ctx,
                    'Drag and zoom to frame your picture',
                    '拖曳與縮放，框出想要的畫面',
                  ),
                ),
                onTap: () => Navigator.pop(ctx, 'adjust'),
              ),
              ListTile(
                leading: const Icon(Icons.delete_outline),
                title: Text(tr(ctx, 'Remove picture', '移除頭像')),
                onTap: () => Navigator.pop(ctx, 'remove'),
              ),
            ],
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (action == 'pick') await _pick();
    if (action == 'adjust') await _adjust();
    if (action == 'remove') _remove();
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _bytes;
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: tr(context, 'Profile picture', '個人頭像'),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: _menu,
        child: Container(
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                colors.primary.withValues(alpha: .9),
                colors.primary.withValues(alpha: .25),
              ],
            ),
          ),
          child: bytes == null
              ? CircleAvatar(
                  radius: widget.radius,
                  backgroundColor: colors.primary.withValues(alpha: .16),
                  foregroundColor: colors.primary,
                  child: Icon(Icons.person_outline, size: widget.radius),
                )
              : ProfilePicView(
                  bytes: bytes,
                  transform: profilePicTransform(widget.database),
                  radius: widget.radius,
                ),
        ),
      ),
    );
  }
}

/// Bottom-sheet editor: drag to reposition, pinch or use the slider to
/// zoom, with a circular preview exactly as the avatar will render.
/// Returns the chosen transform, or null when cancelled.
Future<ProfilePicTransform?> showProfilePicEditor(
  BuildContext context, {
  required Uint8List bytes,
  required ProfilePicTransform initial,
}) {
  return showModalBottomSheet<ProfilePicTransform>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => _ProfilePicEditor(bytes: bytes, initial: initial),
  );
}

class _ProfilePicEditor extends StatefulWidget {
  const _ProfilePicEditor({required this.bytes, required this.initial});
  final Uint8List bytes;
  final ProfilePicTransform initial;

  @override
  State<_ProfilePicEditor> createState() => _ProfilePicEditorState();
}

class _ProfilePicEditorState extends State<_ProfilePicEditor> {
  static const _previewRadius = 120.0;
  late ProfilePicTransform _transform = widget.initial;
  double _startScale = 1;
  Offset _startFocal = Offset.zero;
  ProfilePicTransform _startTransform = ProfilePicTransform.identity;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              tr(context, 'Adjust position', '調整位置'),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            Text(
              tr(
                context,
                'Drag to move, pinch or slide to zoom',
                '拖曳移動，雙指或滑桿縮放',
              ),
              style: TextStyle(color: colors.onSurfaceVariant, fontSize: 13),
            ),
            const SizedBox(height: 20),
            GestureDetector(
              key: const Key('profile-pic-editor-preview'),
              onScaleStart: (details) {
                _startScale = _transform.scale;
                _startFocal = details.focalPoint;
                _startTransform = _transform;
              },
              onScaleUpdate: (details) {
                final delta = details.focalPoint - _startFocal;
                setState(() {
                  _transform = _startTransform.copyWith(
                    dx: _startTransform.dx + delta.dx / _previewRadius,
                    dy: _startTransform.dy + delta.dy / _previewRadius,
                    scale: _startScale * details.scale,
                  );
                });
              },
              child: Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      colors.primary,
                      colors.primary.withValues(alpha: .3),
                    ],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: colors.primary.withValues(alpha: .35),
                      blurRadius: 24,
                      spreadRadius: 2,
                    ),
                  ],
                ),
                child: ProfilePicView(
                  bytes: widget.bytes,
                  transform: _transform,
                  radius: _previewRadius,
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                const Icon(Icons.zoom_out, size: 20),
                Expanded(
                  child: Slider(
                    value: _transform.scale,
                    min: 1,
                    max: 3,
                    divisions: 40,
                    label: '${_transform.scale.toStringAsFixed(1)}×',
                    onChanged: (v) => setState(
                      () => _transform = _transform.copyWith(scale: v),
                    ),
                  ),
                ),
                const Icon(Icons.zoom_in, size: 20),
              ],
            ),
            Row(
              children: [
                TextButton.icon(
                  onPressed: () =>
                      setState(() => _transform = ProfilePicTransform.identity),
                  icon: const Icon(Icons.restart_alt, size: 18),
                  label: Text(tr(context, 'Reset', '重設')),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(tr(context, 'Cancel', '取消')),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: () => Navigator.pop(context, _transform),
                  child: Text(tr(context, 'Save', '儲存')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
