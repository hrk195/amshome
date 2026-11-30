import 'dart:io';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/attendance_api.dart';
import '../../core/file_upload.dart';
import '../../core/geo_mock.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import 'attendance_slots.dart';

/// Chấm công bằng hình ảnh.
/// - Có `shop` (đi từ Cửa hàng -> Chấm công) thì chấm cho đúng cửa hàng đó.
/// - Không có thì chấm theo cửa hàng trong lịch làm việc hôm nay.
class AttendancePage extends StatefulWidget {
  final StoreItem? shop;

  const AttendancePage({super.key, this.shop});

  @override
  State<AttendancePage> createState() => _AttendancePageState();
}

class _AttendancePageState extends State<AttendancePage> {
  static const String _pinPrefKey = 'atd_pin_location';

  final ImagePicker _picker = ImagePicker();

  List<PlanItem> _plans = [];

  /// Các lần chấm công hôm nay của cửa hàng này — dùng để lấp ảnh vào 4 ô.
  List<AtdRecord> _records = [];
  bool _loading = true;
  bool _uploading = false;
  String? _uploadStep;
  String? _error;

  ShopGeo? _shopGeo;
  GeoPoint? _geo;
  bool _geoLoading = false;
  String? _geoMessage;

  /// Ghim vị trí: mỗi lần bật sẽ chọn 1 điểm ngẫu nhiên cách cửa hàng 1-20 m.
  bool _pinLocation = true;
  double? _pinMeters;

  @override
  void initState() {
    super.initState();
    _boot();
  }

  Future<void> _boot() async {
    try {
      final sp = await SharedPreferences.getInstance();
      final saved = sp.getBool(_pinPrefKey);
      if (mounted && saved != null) setState(() => _pinLocation = saved);
    } catch (_) {}
    await _loadPlans();
  }

  StoreItem? get _shop => widget.shop;

  PlanItem? get _todayPlan {
    if (_plans.isEmpty) return null;
    final shopId = _shop?.shopId;
    if (shopId == null) return _plans.first;
    for (final p in _plans) {
      if (p.shopId == shopId) return p;
    }
    return null;
  }

  int? get _shopId =>
      _shop?.shopId ?? (_plans.isEmpty ? null : _plans.first.shopId);

  String get _shopCode =>
      _shop?.shopCode ?? _todayPlan?.shopCode ?? '';

  int? get _shiftId => _todayPlan?.shiftId;

  String? get _planUuid => _todayPlan?.uuid;

  Future<void> _loadPlans() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final all = await AttendanceApi.plansForDate(DateTime.now());
      final shop = _shop;
      final list =
          shop == null ? all : all.where((p) => p.shopId == shop.shopId).toList();
      if (!mounted) return;
      setState(() {
        _plans = list;
        _loading = false;
      });
      await _loadRecords();
      await _resolveGeo();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = shortError(e);
      });
      await _resolveGeo();
    }
  }

  /// Đọc lại bảng công hôm nay để biết ô nào đã có ảnh.
  Future<void> _loadRecords() async {
    try {
      final all = await AttendanceApi.recordsForDate(DateTime.now());
      final shopId = _shopId;
      final list = shopId == null
          ? all
          : all.where((r) => r.shopId == shopId).toList();
      list.sort((a, b) {
        final x = a.atdTime;
        final y = b.atdTime;
        if (x == null || y == null) return 0;
        return x.compareTo(y);
      });
      if (!mounted) return;
      setState(() => _records = list);
    } catch (_) {
      // Không đọc được bảng công thì giữ nguyên danh sách đang có.
    }
  }

  /// Xác định vị trí sẽ gửi lên server.
  /// - Ghim bật + cửa hàng có toạ độ: điểm ngẫu nhiên cách cửa hàng 1-20 m.
  /// - Ghim tắt: GPS thật của máy.
  /// - Cửa hàng chưa có toạ độ: luôn dùng GPS thật và báo rõ cho người dùng.
  Future<void> _resolveGeo() async {
    final shopId = _shopId;
    if (!mounted) return;
    setState(() {
      _geoLoading = true;
      _geoMessage = null;
    });

    ShopGeo? geo = _shopGeo;
    if ((geo == null || !geo.isValid) && shopId != null && shopId > 0) {
      try {
        geo = await AttendanceApi.shopCoordinates(shopId);
      } catch (_) {
        geo = null;
      }
    }
    if (!mounted) return;

    if (geo != null && geo.isValid) {
      _shopGeo = geo;
      if (_pinLocation) {
        final pinned = MockLocation.randomFromShop(geo);
        setState(() {
          _geoLoading = false;
          _geo = pinned.point;
          _pinMeters = pinned.meters;
          _geoMessage = null;
        });
        return;
      }
      setState(() {
        _geoLoading = false;
        _pinMeters = null;
      });
      await _useRealGps();
      return;
    }

    setState(() {
      _geoLoading = false;
      _pinMeters = null;
      _geoMessage =
          'Cửa hàng này chưa có toạ độ trong hệ thống — đang dùng GPS thật của máy';
    });
    await _useRealGps();
  }

  Future<void> _useRealGps() async {
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        if (mounted) {
          setState(() => _geoMessage = 'Chưa được cấp quyền vị trí');
        }
        return;
      }
      final p = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 20),
      );
      if (!mounted) return;
      setState(() {
        _geo = GeoPoint(p.latitude, p.longitude, accuracy: p.accuracy);
        _geoMessage = null;
      });
    } catch (_) {
      if (mounted) setState(() => _geoMessage = 'Không lấy được vị trí GPS');
    }
  }

  Future<void> _togglePin(bool value) async {
    setState(() => _pinLocation = value);
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setBool(_pinPrefKey, value);
    } catch (_) {}

    final geo = _shopGeo;
    if (value) {
      // Mỗi lần bật lại: bốc khoảng cách ngẫu nhiên mới trong 1-20 m.
      if (geo != null && geo.isValid) {
        final pinned = MockLocation.randomFromShop(geo);
        setState(() {
          _geo = pinned.point;
          _pinMeters = pinned.meters;
          _geoMessage = null;
        });
      } else {
        await _resolveGeo();
      }
      return;
    }
    setState(() => _pinMeters = null);
    await _useRealGps();
  }

  double? get _distanceToShop {
    final geo = _shopGeo;
    final me = _geo;
    if (geo == null || me == null) return null;
    return distanceMeters(geo.latitude, geo.longitude, me.latitude, me.longitude);
  }

  /// Chọn nguồn ảnh: camera hoặc thư viện ảnh.
  Future<ImageSource?> _chooseImageSource() {
    return showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 6),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined,
                  color: AppColors.primary),
              title: const Text('Chụp ảnh'),
              subtitle: const Text('Mở camera để chụp ngay'),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined,
                  color: AppColors.primary),
              title: const Text('Chọn từ thư viện ảnh'),
              subtitle: const Text('Lấy ảnh đã có trong máy'),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.close, color: AppColors.textSecondary),
              title: const Text('Huỷ'),
              onTap: () => Navigator.pop(ctx, null),
            ),
          ],
        ),
      ),
    );
  }

  Future<XFile?> _pickPhoto() async {
    final source = await _chooseImageSource();
    if (source == null) return null;
    return _picker.pickImage(
      source: source,
      preferredCameraDevice: CameraDevice.front,
      imageQuality: 70,
      maxWidth: 960,
      maxHeight: 1280,
    );
  }

  Future<void> _chamCong(bool checkIn) async {
    final shopId = _shopId;
    if (shopId == null) {
      _toast('Hôm nay bạn chưa có lịch làm việc tại cửa hàng này.');
      return;
    }

    if (_geo == null) {
      await _resolveGeo();
    }

    XFile? photo;
    try {
      photo = await _pickPhoto();
    } catch (e) {
      _toast('Không mở được ảnh: ${shortError(e)}');
      return;
    }
    if (photo == null) return;

    final bytes = await File(photo.path).readAsBytes();
    if (bytes.isEmpty) {
      _toast('Ảnh rỗng, chọn lại giúp mình.');
      return;
    }

    if (!mounted) return;
    final dist = _distanceToShop;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(checkIn ? 'Xác nhận chấm công vào' : 'Xác nhận chấm công ra'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.file(
                File(photo!.path),
                height: 200,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              DateFormat('HH:mm dd/MM/yyyy').format(DateTime.now()),
              style:
                  const TextStyle(fontSize: 13, color: AppColors.textSecondary),
            ),
            if (_geo != null) ...[
              const SizedBox(height: 4),
              Text(
                'Vị trí: ${_geo!.coords}',
                style: const TextStyle(
                    fontSize: 11.5, color: AppColors.textSecondary),
              ),
            ],
            if (dist != null) ...[
              const SizedBox(height: 2),
              Text(
                'Cách cửa hàng ${dist.round()} m',
                style: const TextStyle(
                    fontSize: 11.5, color: AppColors.textSecondary),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Huỷ'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Gửi'),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    final now = DateTime.now();
    setState(() {
      _uploading = true;
      _uploadStep = 'Đang tải ảnh lên hệ thống...';
    });

    try {
      // 1) Upload ảnh lên service file, nhận URL (giống bản Android).
      final uploaded = await FileUploader.uploadImage(
        filePath: photo.path,
        at: now,
        shopCode: _shopCode,
      );
      final photoUrl = uploaded.url;

      if (!mounted) return;
      setState(() => _uploadStep = 'Đang gửi dữ liệu chấm công...');

      // 2) Gửi bản ghi chấm công với URL ảnh + UUID lịch + shift.
      final res = await AttendanceApi.uploadAttendance(
        shopId: shopId,
        photoUrl: photoUrl,
        checkIn: checkIn,
        latitude: _geo?.latitude,
        longitude: _geo?.longitude,
        accuracy: _geo?.accuracy,
        shiftId: _shiftId,
        planUuid: _planUuid,
        at: now,
      );

      if (!res.ok) {
        throw Exception(res.message.isNotEmpty ? res.message : 'Gửi thất bại');
      }

      if (!mounted) return;
      setState(() => _uploadStep = 'Đang kiểm tra lại bảng công...');

      // 3) Server luôn trả OK, nên phải đọc lại bảng công để chắc chắn đã lưu.
      AtdRecord? saved;
      for (var i = 0; i < 4; i++) {
        saved = await AttendanceApi.findRecord(at: now, checkIn: checkIn);
        if (saved != null) break;
        await Future.delayed(const Duration(seconds: 2));
      }

      if (!mounted) return;
      // Lấp ảnh vào đúng ô chấm công (giống Android).
      await _loadRecords();
      if (!mounted) return;
      if (saved != null) {
        _toast(checkIn
            ? 'Đã chấm công vào • ảnh đã được lưu'
            : 'Đã chấm công ra • ảnh đã được lưu');
      } else {
        _toast('Hệ thống chưa ghi nhận lần chấm này. Thử gửi lại hoặc báo quản trị.');
      }
    } catch (e) {
      if (mounted) _toast('Gửi chấm công thất bại: ${shortError(e)}');
    } finally {
      if (mounted) {
        setState(() {
          _uploading = false;
          _uploadStep = null;
        });
      }
    }
  }

  void _toast(String msg) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  String _geoText() {
    if (_geo != null) {
      final d = _distanceToShop;
      final base = 'Vị trí: ${_geo!.coords}';
      if (d != null) return '$base • cách cửa hàng ${d.round()} m';
      return base;
    }
    if (_geoLoading) return 'Đang xác định vị trí...';
    return _geoMessage ?? 'Chưa có vị trí';
  }

  String get _pinTitle {
    if (!_pinLocation) return 'Vị trí thật (GPS của máy)';
    final m = _pinMeters;
    if (m == null) return 'Ghim vị trí cách cửa hàng 1-20 m';
    return 'Ghim vị trí cách cửa hàng ${m.round()} m';
  }

  @override
  Widget build(BuildContext context) {
    final shop = _shop;
    final plan = _todayPlan;
    final shopName = shop?.shopName ?? plan?.shopName ?? '';
    final shopCode = shop?.shopCode ?? plan?.shopCode ?? '';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Chấm công'),
        actions: [
          IconButton(
            onPressed: () {
              _loadPlans();
            },
            icon: const Icon(Icons.refresh, size: 20),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.storefront,
                        size: 18, color: AppColors.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        shopName.isEmpty ? 'Cửa hàng' : shopName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
                if (shopCode.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    shopCode,
                    style: const TextStyle(
                        fontSize: 12, color: AppColors.textSecondary),
                  ),
                ],
                const SizedBox(height: 10),
                Row(
                  children: [
                    Icon(
                      _geo != null ? Icons.gps_fixed : Icons.gps_off,
                      size: 16,
                      color:
                          _geo != null ? AppColors.success : AppColors.warning,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        _geoText(),
                        style: const TextStyle(
                            fontSize: 12, color: AppColors.textSecondary),
                      ),
                    ),
                  ],
                ),
                if (_geoMessage != null) ...[
                  const SizedBox(height: 6),
                  Container(
                    width: double.infinity,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF6E5),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.info_outline,
                            size: 15, color: AppColors.warning),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            _geoMessage!,
                            style: const TextStyle(
                                fontSize: 11.5, color: AppColors.textPrimary),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Icon(Icons.schedule,
                        size: 16, color: AppColors.textSecondary),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        _planText(plan),
                        style: const TextStyle(
                            fontSize: 12, color: AppColors.textSecondary),
                      ),
                    ),
                  ],
                ),
                const Divider(height: 22),
                Row(
                  children: [
                    const Icon(Icons.pin_drop_outlined,
                        size: 17, color: AppColors.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _pinTitle,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _pinLocation
                                ? 'Mỗi lần bật sẽ đổi khoảng cách ngẫu nhiên 1-20 m'
                                : 'Đang dùng GPS thật của máy',
                            style: const TextStyle(
                                fontSize: 11.5, color: AppColors.textSecondary),
                          ),
                        ],
                      ),
                    ),
                    Switch(
                      value: _pinLocation,
                      onChanged: (v) => _togglePin(v),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 30),
              child: LoadingView(message: 'Đang kiểm tra lịch làm việc...'),
            )
          else if (_error != null)
            EmptyView(message: _error!, icon: Icons.cloud_off_outlined)
          else if (_plans.isEmpty && _shop == null)
            const EmptyView(
              message: 'Hôm nay bạn chưa có lịch làm việc',
              icon: Icons.event_busy_outlined,
            ),
          if (!_loading) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
              ),
              child: AttendanceSlots(
                records: _records,
                uploading: _uploading,
                onTapEmpty: (slot) =>
                    _chamCong(slot == 0 || slot == 2),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: _actionButton(
                    label: 'Chấm công vào',
                    icon: Icons.login,
                    color: AppColors.success,
                    onTap: _uploading ? null : () => _chamCong(true),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _actionButton(
                    label: 'Chấm công ra',
                    icon: Icons.logout,
                    color: AppColors.warning,
                    onTap: _uploading ? null : () => _chamCong(false),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF6E5),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline, size: 16, color: AppColors.warning),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Ảnh chấm công được tải lên hệ thống ảnh rồi gửi kèm toạ độ GPS. '
                      'Có thể chụp ảnh mới hoặc chọn ảnh có sẵn trong thư viện. '
                      'Giữ ứng dụng mở cho tới khi có thông báo kết quả.',
                      style: TextStyle(
                          fontSize: 12, color: AppColors.textPrimary),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (_uploading)
            Padding(
              padding: const EdgeInsets.only(top: 20),
              child: Center(
                child: Column(
                  children: [
                    const CircularProgressIndicator(strokeWidth: 2.4),
                    const SizedBox(height: 10),
                    Text(_uploadStep ?? 'Đang gửi ảnh chấm công...',
                        style: const TextStyle(fontSize: 12.5)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  String _planText(PlanItem? plan) {
    if (plan == null) {
      return 'Ca làm việc: chưa có trong lịch hôm nay';
    }
    final shift = plan.shift;
    if (shift == null) return 'Ca làm việc: chưa có thông tin ca';
    final time = shift.timeText;
    return time.isEmpty ? 'Ca: ${shift.code}' : 'Ca: ${shift.code} • $time';
  }

  Widget _actionButton({
    required String label,
    required IconData icon,
    required Color color,
    required VoidCallback? onTap,
  }) {
    return SizedBox(
      height: 92,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: color.withOpacity(0.35)),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: color, size: 28),
              const SizedBox(height: 8),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
