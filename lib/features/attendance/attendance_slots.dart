import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/attendance_api.dart';
import '../../core/theme.dart';
import '../../widgets/photo_viewer.dart';

/// Khối 4 ô chấm công giống bản Android:
/// Vào • Ra • Vào • Ra. Ô nào đã chấm thì ảnh lấp vào ô đó (kèm giờ),
/// ô chưa chấm hiện khung camera trống. Bấm vào ảnh để xem to.
class AttendanceSlots extends StatelessWidget {
  /// Các lần chấm công trong ngày (đã lọc theo cửa hàng nếu cần).
  final List<AtdRecord> records;

  /// Đang tải ảnh lên -> hiện vòng xoay ở ô sắp lấp.
  final bool uploading;

  final ValueChanged<int>? onTapEmpty;

  const AttendanceSlots({
    super.key,
    required this.records,
    this.uploading = false,
    this.onTapEmpty,
  });

  static const List<String> _labels = [
    'Chấm công vào',
    'Chấm công ra',
    'Chấm công vào',
    'Chấm công ra',
  ];

  static const List<bool> _isCheckIn = [true, false, true, false];

  /// Chia các lần chấm công vào đúng ô: lần vào thứ n -> ô "vào" thứ n,
  /// lần ra thứ n -> ô "ra" thứ n (giống thứ tự bản Android).
  List<AtdRecord?> _assign() {
    final sorted = [...records]..sort((a, b) {
        final x = a.atdTime;
        final y = b.atdTime;
        if (x == null && y == null) return 0;
        if (x == null) return 1;
        if (y == null) return -1;
        return x.compareTo(y);
      });

    final inCount = <AtdRecord>[];
    final outCount = <AtdRecord>[];
    for (final r in sorted) {
      if (r.isCheckIn) {
        inCount.add(r);
      } else {
        outCount.add(r);
      }
    }

    return [
      inCount.isNotEmpty ? inCount[0] : null,
      outCount.isNotEmpty ? outCount[0] : null,
      inCount.length > 1 ? inCount[1] : null,
      outCount.length > 1 ? outCount[1] : null,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final slots = _assign();
    final done = slots.where((e) => e != null).length;
    final firstEmpty = slots.indexWhere((e) => e == null);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.camera_alt_outlined,
                size: 17, color: AppColors.primary),
            const SizedBox(width: 6),
            const Text(
              'Chấm công',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: done >= 4 ? const Color(0xFFE6F7EE) : AppColors.primaryLight,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                '$done/4 lần',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: done >= 4 ? AppColors.success : AppColors.primary,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: _slot(context, 0, slots[0], firstEmpty)),
            const SizedBox(width: 10),
            Expanded(child: _slot(context, 1, slots[1], firstEmpty)),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: _slot(context, 2, slots[2], firstEmpty)),
            const SizedBox(width: 10),
            Expanded(child: _slot(context, 3, slots[3], firstEmpty)),
          ],
        ),
      ],
    );
  }

  Widget _slot(
    BuildContext context, int index, AtdRecord? record, int firstEmpty) {
    final checkIn = _isCheckIn[index];
    final color = checkIn ? AppColors.success : AppColors.warning;
    final label = _labels[index];
    final isNext = uploading && record == null && index == firstEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
        const SizedBox(height: 5),
        AspectRatio(
          aspectRatio: 0.78,
          child: record != null
              ? _filled(context, record)
              : _empty(context, index, color, isNext),
        ),
      ],
    );
  }

  Widget _filled(BuildContext context, AtdRecord record) {
    final time = record.atdTime == null
        ? ''
        : DateFormat('HH:mm:ss dd-MM-yyyy').format(record.atdTime!);
    return InkWell(
      borderRadius: BorderRadius.circular(9),
      onTap: () => PhotoViewerPage.open(
        context,
        imageUrl: record.photo,
        title: record.isCheckIn ? 'Chấm công vào' : 'Chấm công ra',
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(9),
        child: Stack(
          fit: StackFit.expand,
          children: [
            record.photo.isEmpty
                ? Container(
                    color: const Color(0xFFF0F3F5),
                    child: const Icon(Icons.image_not_supported_outlined,
                        size: 24, color: AppColors.textSecondary),
                  )
                : Image.network(
                    record.photo,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Container(
                      color: const Color(0xFFF0F3F5),
                      child: const Icon(Icons.broken_image_outlined,
                          size: 24, color: AppColors.textSecondary),
                    ),
                  ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
                color: const Color(0xB3000000),
                child: Text(
                  time,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 9.5,
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            Positioned(
              right: 4,
              top: 4,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: (record.isCheckIn
                          ? AppColors.success
                          : AppColors.warning)
                      .withOpacity(0.92),
                  borderRadius: BorderRadius.circular(5),
                ),
                child: const Icon(Icons.check, size: 11, color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _empty(BuildContext context, int index, Color color, bool busy) {
    return InkWell(
      borderRadius: BorderRadius.circular(9),
      onTap: onTapEmpty == null ? null : () => onTapEmpty!(index),
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFFF7F9FA),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: AppColors.divider),
        ),
        child: Center(
          child: busy
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.2),
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.photo_camera_outlined,
                        size: 28, color: color.withOpacity(0.75)),
                    const SizedBox(height: 5),
                    Text(
                      'Chưa chấm',
                      style: TextStyle(
                        fontSize: 10.5,
                        color: color.withOpacity(0.85),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
