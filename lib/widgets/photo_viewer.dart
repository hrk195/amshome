import 'dart:io';

import 'package:flutter/material.dart';

/// Xem ảnh toàn màn hình, zoom bằng 2 ngón — giống bản Android
/// khi bấm vào ảnh nhỏ ở mục Lịch làm việc hoặc ô chấm công.
class PhotoViewerPage extends StatelessWidget {
  final String? imageUrl;
  final String? filePath;
  final String? title;

  const PhotoViewerPage({
    super.key,
    this.imageUrl,
    this.filePath,
    this.title,
  });

  static Future<void> open(
    BuildContext context, {
    String? imageUrl,
    String? filePath,
    String? title,
  }) {
    return Navigator.of(context).push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => PhotoViewerPage(
          imageUrl: imageUrl,
          filePath: filePath,
          title: title,
        ),
      ),
    );
  }

  Widget _photo() {
    final url = (imageUrl ?? '').trim();
    if (url.isNotEmpty) {
      return Image.network(
        url,
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => const _BrokenPhoto(),
      );
    }
    final path = (filePath ?? '').trim();
    if (path.isNotEmpty) {
      return Image.file(
        File(path),
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => const _BrokenPhoto(),
      );
    }
    return const _BrokenPhoto();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Text(
          title ?? 'Ảnh chấm công',
          style: const TextStyle(fontSize: 15, color: Colors.white),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.close, color: Colors.white),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
      body: Center(
        child: InteractiveViewer(
          minScale: 1,
          maxScale: 6,
          boundaryMargin: const EdgeInsets.all(24),
          child: SizedBox.expand(
            child: _photo(),
          ),
        ),
      ),
    );
  }
}

class _BrokenPhoto extends StatelessWidget {
  const _BrokenPhoto();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.broken_image_outlined, color: Colors.white54, size: 42),
          SizedBox(height: 8),
          Text(
            'Không tải được ảnh',
            style: TextStyle(color: Colors.white54, fontSize: 12.5),
          ),
        ],
      ),
    );
  }
}
