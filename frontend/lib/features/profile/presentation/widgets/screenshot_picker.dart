import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:glance_app/core/theme/app_colors.dart';
import 'package:image_picker/image_picker.dart';

/// UC 45: optional screenshot for a bug report.
/// [onChanged] gives the picked file path, or null when removed.
class ScreenshotPicker extends StatefulWidget {
  const ScreenshotPicker({super.key, required this.onChanged});

  final ValueChanged<String?> onChanged;

  @override
  State<ScreenshotPicker> createState() => _ScreenshotPickerState();
}

class _ScreenshotPickerState extends State<ScreenshotPicker> {
  Uint8List? _bytes;
  String? _name;

  Future<void> _pick() async {
    try {
      final XFile? file =
          await ImagePicker().pickImage(source: ImageSource.gallery);
      if (file == null) return;
      final Uint8List bytes = await file.readAsBytes();
      if (!mounted) return;
      setState(() {
        _bytes = bytes;
        _name = file.name;
      });
      widget.onChanged(file.path);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Could not open the gallery')));
    }
  }

  void _remove() {
    setState(() {
      _bytes = null;
      _name = null;
    });
    widget.onChanged(null);
  }

  @override
  Widget build(BuildContext context) {
    if (_bytes == null) {
      return InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: _pick,
        child: Container(
          height: 76,
          decoration: BoxDecoration(
            color: AppColors.fieldFill,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.borderStrong),
          ),
          child: const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.add_photo_alternate_outlined, color: AppColors.primary),
              SizedBox(width: 10),
              Text(
                'Attach a screenshot (optional)',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.fieldFill,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Image.memory(_bytes!, width: 60, height: 60, fit: BoxFit.cover),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _name ?? 'screenshot',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const Text(
                  'Attached to this report',
                  style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Remove screenshot',
            onPressed: _remove,
            icon: const Icon(Icons.close_rounded, color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }
}
