import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SelectedPhoto {
  final Uint8List bytes;
  final String extension;
  final String mime;
  const SelectedPhoto(this.bytes, this.extension, this.mime);

  static Future<SelectedPhoto> fromFile(XFile file) async {
    if (await file.length() > 5 * 1024 * 1024) {
      throw const FormatException('La imagen debe pesar menos de 5 MB.');
    }
    final b = await file.readAsBytes();
    if (b.length > 5 * 1024 * 1024) {
      throw const FormatException('La imagen debe pesar menos de 5 MB.');
    }
    if (b.length >= 3 && b[0] == 255 && b[1] == 216 && b[2] == 255) {
      return SelectedPhoto(b, 'jpg', 'image/jpeg');
    }
    if (b.length >= 8 &&
        b[0] == 137 &&
        b[1] == 80 &&
        b[2] == 78 &&
        b[3] == 71) {
      return SelectedPhoto(b, 'png', 'image/png');
    }
    if (b.length >= 12 &&
        String.fromCharCodes(b.take(4)) == 'RIFF' &&
        String.fromCharCodes(b.skip(8).take(4)) == 'WEBP') {
      return SelectedPhoto(b, 'webp', 'image/webp');
    }
    throw const FormatException('Selecciona una imagen JPG, PNG o WEBP.');
  }

  static Future<void> removePrevious(String bucket, String url) async {
    final client = Supabase.instance.client;
    final uid = client.auth.currentUser?.id;
    if (uid == null || url.isEmpty) return;
    final storage = client.storage.from(bucket);
    final base = Uri.parse(storage.getPublicUrl(''));
    final prefix = base.path.endsWith('/') ? base.path : '${base.path}/';
    final target = Uri.tryParse(url);
    if (target == null ||
        !target.hasAuthority ||
        (target.scheme != 'http' && target.scheme != 'https') ||
        target.origin != base.origin ||
        !target.path.startsWith(prefix)) {
      return;
    }
    final path = target.path.substring(prefix.length);
    if (!path.startsWith('$uid/') || path.split('/').length != 2) return;
    await storage.remove([path]);
  }

  Future<String> upload(String bucket) async {
    final client = Supabase.instance.client;
    final uid = client.auth.currentUser?.id;
    if (uid == null) throw StateError('Inicia sesión nuevamente.');
    final suffix = Random.secure().nextInt(1 << 30);
    final path =
        '$uid/${DateTime.now().microsecondsSinceEpoch}_$suffix.$extension';
    final storage = client.storage.from(bucket);
    await storage.uploadBinary(path, bytes,
        fileOptions: FileOptions(contentType: mime, upsert: false));
    return storage.getPublicUrl(path);
  }
}

class PhotoSelector extends StatefulWidget {
  final SelectedPhoto? photo;
  final String url;
  final ValueChanged<SelectedPhoto?> onChanged;
  final bool enabled;
  const PhotoSelector(
      {super.key,
      required this.photo,
      required this.url,
      required this.onChanged,
      this.enabled = true});

  @override
  State<PhotoSelector> createState() => _PhotoSelectorState();
}

class _PhotoSelectorState extends State<PhotoSelector> {
  bool _picking = false;
  Future<void> _pick(ImageSource source) async {
    if (_picking) return;
    setState(() => _picking = true);
    try {
      final file = await ImagePicker().pickImage(
          source: source, maxWidth: 1200, maxHeight: 1200, imageQuality: 82);
      if (file == null) return;
      final photo = await SelectedPhoto.fromFile(file);
      if (mounted) widget.onChanged(photo);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(e is FormatException
              ? e.message
              : 'No se pudo abrir la cámara o galería. Revisa los permisos.')));
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final placeholder = ColoredBox(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        child: const Center(child: Icon(Icons.image_outlined, size: 44)));
    final enabled = widget.enabled && !_picking;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: SizedBox(
              height: 150,
              child: widget.photo != null
                  ? Image.memory(widget.photo!.bytes,
                      fit: BoxFit.contain,
                      errorBuilder: (context, error, stack) => placeholder)
                  : widget.url.isNotEmpty
                      ? Image.network(widget.url,
                          fit: BoxFit.contain,
                          errorBuilder: (context, error, stack) => placeholder)
                      : placeholder)),
      const SizedBox(height: 8),
      Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 4,
          children: [
            OutlinedButton.icon(
                onPressed: enabled ? () => _pick(ImageSource.camera) : null,
                icon: const Icon(Icons.camera_alt_outlined),
                label: const Text('Cámara')),
            OutlinedButton.icon(
                onPressed: enabled ? () => _pick(ImageSource.gallery) : null,
                icon: const Icon(Icons.photo_library_outlined),
                label: const Text('Galería')),
            if (widget.photo != null || widget.url.isNotEmpty)
              TextButton.icon(
                  onPressed: enabled ? () => widget.onChanged(null) : null,
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Quitar foto')),
          ]),
      if (_picking) const LinearProgressIndicator(),
    ]);
  }
}
