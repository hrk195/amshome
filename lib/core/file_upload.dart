import 'dart:io';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import 'api_client.dart';

/// Kết quả 1 lần upload: URL truy cập được + tên file hệ thống đã lưu.
class UploadedFile {
  final String url;
  final String fileName;

  const UploadedFile(this.url, this.fileName);
}

/// Tải ảnh lên service file của hệ thống (files.acacy.com.vn).
///
/// Bản Android không gửi base64 trong body chấm công: nó upload ảnh lên
/// service file trước, nhận về URL rồi mới gửi URL đó trong `atd_photo`.
/// Đây là lý do ảnh chấm công trên iOS trước đây không lưu được.
class FileUploader {
  FileUploader._();

  static const String _base = 'https://files.acacy.com.vn';

  /// Khoá dùng cho service file (giống bản web của hệ thống).
  static const String _secretKey = '1LE/VyHivhRLnpri6VQIJqtNcXmT1qMAGagCVoymU6Y=';

  static final Dio _dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 30),
    receiveTimeout: const Duration(seconds: 90),
    sendTimeout: const Duration(seconds: 90),
    validateStatus: (_) => true,
  ));

  /// Tải ảnh lên, trả về URL đầy đủ dùng được cho `atd_photo`
  /// (và đúng tên file mà hệ thống đã lưu).
  ///
  /// [drawText] là dòng chữ đỏ được service vẽ lên ảnh.
  /// Mặc định giống hệt bản Android:
  /// "SAMSUNG - ShopCode: C004500802 - Date: 27/11/2026 07:42:33"
  static Future<UploadedFile> uploadImage({
    required String filePath,
    DateTime? at,
    String? drawText,
    String? shopCode,
  }) async {
    final when = at ?? DateTime.now();
    final projectCode = (ApiClient.I.projectCode ?? '').trim();
    final folder = 'image/${projectCode.isEmpty ? 'SSDA' : projectCode}/${_ymd(when)}';
    final name = _fileName(when);

    final form = FormData();
    form.files.add(MapEntry(
      'file',
      await MultipartFile.fromFile(filePath, filename: name),
    ));
    form.fields
      ..add(const MapEntry('vertical-align', 'top'))
      ..add(const MapEntry('horizontal-align', 'left'))
      ..add(MapEntry('draw-text', drawText ?? _stamp(when, shopCode)));

    final res = await _dio.post(
      '$_base/upload',
      data: form,
      options: Options(headers: {
        'secret-key': _secretKey,
        'project': 'files',
        'folder': folder,
      }),
    );

    final body = res.data;
    if (body is Map) {
      final url2 = (body['url2'] ?? '').toString();
      final url = (body['url'] ?? '').toString();
      final savedName = (body['fileName'] ?? name).toString();
      final shortName = savedName.contains('/')
          ? savedName.split('/').last
          : savedName;
      // url2 dạng "/fp/files/image/..." -> đúng dạng URL mà bản Android lưu.
      if (url2.isNotEmpty) {
        final full = url2.startsWith('http') ? url2 : '$_base$url2';
        return UploadedFile(full, shortName);
      }
      if (url.isNotEmpty) return UploadedFile(url, shortName);
    }
    debugPrint('upload image failed: ${res.statusCode} ${res.data}');
    throw Exception(
      res.statusCode == 200
          ? 'Máy chủ ảnh không trả về đường dẫn'
          : 'Tải ảnh thất bại (${res.statusCode})',
    );
  }

  /// Kiểm tra nhanh file ảnh có đọc được không.
  static Future<bool> exists(String path) async {
    try {
      final f = File(path);
      return await f.exists() && await f.length() > 0;
    } catch (_) {
      return false;
    }
  }

  static String _two(int v) => v.toString().padLeft(2, '0');

  static String _ymd(DateTime d) =>
      '${d.year}${_two(d.month)}${_two(d.day)}';

  /// Dòng chữ đỏ in lên ảnh — đúng định dạng bản Android:
  /// `SAMSUNG - ShopCode: C004500802 - Date: 27/11/2026 07:42:33`
  static String _stamp(DateTime d, String? shopCode) {
    final code = (shopCode ?? '').trim();
    final date = '${_two(d.day)}/${_two(d.month)}/${d.year} '
        '${_two(d.hour)}:${_two(d.minute)}:${_two(d.second)}';
    if (code.isEmpty) return 'SAMSUNG - Date: $date';
    return 'SAMSUNG - ShopCode: $code - Date: $date';
  }

  /// Tên file y như bản Android gửi lên (xem bản ghi thật trong hệ thống):
  /// IMAGE_20261127_1795740154044_b820764a-2e50-4304-93ce-df9f6245db7e.jpg
  static String _fileName(DateTime d) =>
      'IMAGE_${_ymd(d)}_${d.millisecondsSinceEpoch}_${_uuid()}.jpg';

  static final math.Random _rnd = math.Random.secure();

  static String _uuid() {
    String hex(int len) => List.generate(
          len,
          (_) => _rnd.nextInt(16).toRadixString(16),
        ).join();
    return '${hex(8)}-${hex(4)}-4${hex(3)}-'
        '${(8 + _rnd.nextInt(4)).toRadixString(16)}${hex(3)}-${hex(12)}';
  }
}
