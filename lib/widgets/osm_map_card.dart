import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/theme.dart';

/// Khung bản đồ vị trí cửa hàng (không cần plugin bản đồ):
/// ghép các ô bản đồ OpenStreetMap quanh toạ độ shop, ghim đỏ ở giữa.
class OsmMapCard extends StatelessWidget {
  final double? latitude;
  final double? longitude;
  final String? title;
  final String? address;
  final double height;
  final int zoom;

  const OsmMapCard({
    super.key,
    required this.latitude,
    required this.longitude,
    this.title,
    this.address,
    this.height = 210,
    this.zoom = 16,
  });

  bool get _valid {
    final la = latitude, lo = longitude;
    if (la == null || lo == null) return false;
    if (la == 0 || lo == 0) return false;
    return la.abs() <= 90 && lo.abs() <= 180;
  }

  /// Toạ độ -> ô bản đồ dạng số thực (fractional tile).
  ({double x, double y}) _fractional(double la, double lo) {
    final z = 1 << zoom;
    final x = (lo + 180.0) / 360.0 * z;
    final latRad = la * math.pi / 180.0;
    final y = (1.0 -
            math.log(math.tan(latRad) + 1 / math.cos(latRad)) / math.pi) /
        2.0 *
        z;
    return (x: x, y: y);
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ClipRect(
            child: _valid ? _map() : Container(color: const Color(0xFFE9EEF2)),
          ),
          if (_valid)
            const Center(
              child: Padding(
                padding: EdgeInsets.only(bottom: 26),
                child: Icon(Icons.location_on, color: Color(0xFFE0453A), size: 40),
              ),
            ),
          Positioned(
            left: 10,
            right: 10,
            bottom: 10,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.94),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Row(
                children: [
                  const Icon(Icons.place_outlined,
                      size: 15, color: AppColors.primary),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          (title ?? '').isEmpty
                              ? 'Vị trí cửa hàng'
                              : title!.trim(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        Text(
                          _valid
                              ? ((address ?? '').isEmpty
                                  ? '${latitude!.toStringAsFixed(5)}, ${longitude!.toStringAsFixed(5)}'
                                  : address!.trim())
                              : 'Cửa hàng chưa có toạ độ trên hệ thống',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 11, color: AppColors.textSecondary),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _map() {
    final c = _fractional(latitude!, longitude!);
    final cx = c.x.floor();
    final cy = c.y.floor();
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth.isFinite ? box.maxWidth : 360.0;
        final h = box.maxHeight.isFinite ? box.maxHeight : height;
        final children = <Widget>[];
        for (var dx = -1; dx <= 1; dx++) {
          for (var dy = -1; dy <= 1; dy++) {
            final tx = cx + dx;
            final ty = cy + dy;
            final left = (tx - c.x) * 256.0 + w / 2;
            final top = (ty - c.y) * 256.0 + h / 2;
            children.add(Positioned(
              left: left,
              top: top,
              width: 256,
              height: 256,
              child: Image.network(
                'https://tile.openstreetmap.org/$zoom/$tx/$ty.png',
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) =>
                    Container(color: const Color(0xFFE9EEF2)),
              ),
            ));
          }
        }
        return Stack(children: children);
      },
    );
  }
}
