import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import '../../core/attendance_api.dart';
import '../../core/file_upload.dart';
import '../../core/theme.dart';

/// Mở form giải trình cho một hoặc nhiều vi phạm cùng ngày.
/// Trả về true nếu đã gửi thành công.
Future<bool?> showExplanationSheet(
  BuildContext context, {
  required List<ViolationItem> violations,
  String? shopName,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (_) => _ExplanationSheet(
      violations: violations,
      shopName: shopName,
    ),
  );
}

class _ExplanationSheet extends StatefulWidget {
  final List<ViolationItem> violations;
  final String? shopName;

  const _ExplanationSheet({required this.violations, this.shopName});

  @override
  State<_ExplanationSheet> createState() => _ExplanationSheetState();
}

class _ExplanationSheetState extends State<_ExplanationSheet> {
  final TextEditingController _note = TextEditingController();
  final ImagePicker _picker = ImagePicker();

  String? _photoPath;
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: Colors.white,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Chụp ảnh'),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Chọn từ thư viện'),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;
    final f = await _picker.pickImage(
      source: source,
      imageQuality: 70,
      maxWidth: 960,
      maxHeight: 1280,
    );
    if (f != null) setState(() => _photoPath = f.path);
  }

  Future<void> _submit() async {
    final note = _note.text.trim();
    if (note.isEmpty) {
      setState(() => _error = 'Nhập nội dung giải trình trước đã.');
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final files = <Map<String, dynamic>>[];
      final path = _photoPath;
      if (path != null && File(path).existsSync()) {
        final up = await FileUploader.uploadImage(filePath: path);
        // Hệ thống lưu file với đúng 2 khoá này: file_name + file_url
        // (lấy từ bản ghi giải trình thật trên server).
        files.add({
          'file_name': up.fileName,
          'file_url': up.url,
        });
      }
      final res = await AttendanceApi.registerExplanation(
        violations: widget.violations,
        note: note,
        files: files,
      );
      if (!mounted) return;
      if (res.ok) {
        Navigator.pop(context, true);
      } else {
        setState(() => _error =
            res.message.isNotEmpty ? res.message : 'Gửi giải trình thất bại');
      }
    } catch (e) {
      if (mounted) setState(() => _error = shortError(e));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.violations;
    final date = items.isEmpty ? null : items.first.date;
    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.fact_check_outlined,
                    color: AppColors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Giải trình vi phạm',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context, false),
                  icon: const Icon(Icons.close, size: 20),
                ),
              ],
            ),
            if (date != null)
              Text(
                '${DateFormat('dd/MM/yyyy').format(date)}'
                '${widget.shopName != null && widget.shopName!.isNotEmpty ? ' • ${widget.shopName}' : ''}',
                style: const TextStyle(
                    fontSize: 12.5, color: AppColors.textSecondary),
              ),
            const SizedBox(height: 10),
            ...items.map((v) => Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF3F1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.error_outline,
                          size: 15, color: AppColors.danger),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          v.requestNote.isEmpty ? 'Vi phạm' : v.requestNote,
                          style: const TextStyle(
                              fontSize: 12.5, color: AppColors.textPrimary),
                        ),
                      ),
                    ],
                  ),
                )),
            const SizedBox(height: 12),
            TextField(
              controller: _note,
              maxLines: 4,
              decoration: const InputDecoration(
                labelText: 'Nội dung giải trình',
                hintText: 'Ví dụ: máy mất mạng nên ảnh chưa gửi được…',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 10),
            if (_photoPath != null)
              Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.file(File(_photoPath!),
                        height: 110, fit: BoxFit.cover),
                  ),
                  Positioned(
                    right: 4,
                    top: 4,
                    child: InkWell(
                      onTap: () => setState(() => _photoPath = null),
                      child: Container(
                        padding: const EdgeInsets.all(3),
                        decoration: const BoxDecoration(
                          color: Colors.black54,
                          shape: BoxShape.circle,
                        ),
                        child:
                            const Icon(Icons.close, size: 14, color: Colors.white),
                      ),
                    ),
                  ),
                ],
              )
            else
              OutlinedButton.icon(
                onPressed: _pickPhoto,
                icon: const Icon(Icons.add_a_photo_outlined, size: 18),
                label: const Text('Đính kèm ảnh (không bắt buộc)'),
              ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: const TextStyle(fontSize: 12.5, color: AppColors.danger),
              ),
            ],
            const SizedBox(height: 14),
            ElevatedButton(
              onPressed: _sending ? null : _submit,
              child: _sending
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : const Text('Gửi giải trình'),
            ),
          ],
        ),
      ),
    );
  }
}
