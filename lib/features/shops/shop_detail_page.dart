import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/attendance_api.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import '../../widgets/osm_map_card.dart';
import '../../widgets/photo_viewer.dart';
import '../attendance/attendance_page.dart';
import '../attendance/attendance_slots.dart';

/// Bên trong 1 cửa hàng — giống bản Android:
/// phía trên là bản đồ vị trí shop, phía dưới cùng có 3 nút
/// [Thông tin] [Ảnh tổng quan] [Công Việc].
class ShopDetailPage extends StatefulWidget {
  final StoreItem shop;

  const ShopDetailPage({super.key, required this.shop});

  @override
  State<ShopDetailPage> createState() => _ShopDetailPageState();
}

class _ShopDetailPageState extends State<ShopDetailPage> {
  int _tab = 0;

  List<PlanItem> _plans = [];
  List<AtdRecord> _records = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final shopId = widget.shop.shopId;
    try {
      final plans = await AttendanceApi.plansForDate(DateTime.now());
      final records = await AttendanceApi.recordsForDate(DateTime.now());
      if (!mounted) return;
      setState(() {
        _plans = plans.where((p) => p.shopId == shopId).toList();
        _records = records.where((r) => r.shopId == shopId).toList()
          ..sort((a, b) {
            final x = a.atdTime;
            final y = b.atdTime;
            if (x == null || y == null) return 0;
            return x.compareTo(y);
          });
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = shortError(e);
        _loading = false;
      });
    }
  }

  void _openAttendance() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => AttendancePage(shop: widget.shop)),
    );
    if (!mounted) return;
    _load();
  }

  double? get _lat => _plans.isNotEmpty
      ? _plans.first.latitude
      : null;

  double? get _lng => _plans.isNotEmpty
      ? _plans.first.longitude
      : null;

  @override
  Widget build(BuildContext context) {
    final shop = widget.shop;
    final name = shop.shopName.isEmpty ? shop.shopCode : shop.shopName;
    return Scaffold(
      appBar: AppBar(
        title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loading ? null : _load,
          ),
        ],
      ),
      body: Column(
        children: [
          OsmMapCard(
            latitude: _lat,
            longitude: _lng,
            title: name,
            address: shop.shopAddress,
          ),
          Expanded(child: _body()),
          _bottomBar(),
        ],
      ),
    );
  }

  Widget _body() {
    if (_loading) return const LoadingView(message: 'Đang tải cửa hàng...');
    if (_error != null) {
      return EmptyView(
        message: 'Không tải được dữ liệu cửa hàng.\n$_error',
        icon: Icons.cloud_off_outlined,
      );
    }
    return IndexedStack(
      index: _tab,
      children: [
        _infoTab(),
        _photosTab(),
        _workTab(),
      ],
    );
  }

  Widget _bottomBar() {
    Widget item(int index, IconData icon, String label) {
      final active = _tab == index;
      return Expanded(
        child: InkWell(
          onTap: () => setState(() => _tab = index),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 9),
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(
                  color: active ? AppColors.primary : Colors.transparent,
                  width: 2,
                ),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon,
                    size: 21,
                    color:
                        active ? AppColors.primary : AppColors.textSecondary),
                const SizedBox(height: 2),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                    color:
                        active ? AppColors.primary : AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Material(
      color: Colors.white,
      elevation: 8,
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            item(0, Icons.info_outline, 'Thông tin'),
            item(1, Icons.photo_library_outlined, 'Ảnh tổng quan'),
            item(2, Icons.assignment_outlined, 'Công Việc'),
          ],
        ),
      ),
    );
  }

  // ───────────────────────── THÔNG TIN ─────────────────────────
  Widget _infoTab() {
    final shop = widget.shop;
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        SectionCard(
          title: 'Thông tin cửa hàng',
          child: Column(
            children: [
              KvRow('Mã cửa hàng', shop.shopCode),
              KvRow('Tên cửa hàng',
                  shop.shopName.isEmpty ? '—' : shop.shopName),
              KvRow('Địa chỉ', shop.shopAddress.isEmpty ? '—' : shop.shopAddress),
              KvRow('Loại', shop.type.isEmpty ? '—' : shop.type),
              KvRow('Số ca làm việc', '${shop.shiftIds.length}'),
              KvRow(
                'Toạ độ',
                (_lat == null || _lng == null)
                    ? 'Chưa có'
                    : '${_lat!.toStringAsFixed(5)}, ${_lng!.toStringAsFixed(5)}',
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SectionCard(
          title: 'Ca làm việc hôm nay',
          child: _plans.isEmpty
              ? const Padding(
                  padding: EdgeInsets.symmetric(vertical: 6),
                  child: Text(
                    'Hôm nay chưa có lịch làm việc ở cửa hàng này',
                    style:
                        TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
                  ),
                )
              : Column(
                  children: [
                    for (final p in _plans)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 5),
                        child: Row(
                          children: [
                            const Icon(Icons.schedule,
                                size: 17, color: AppColors.primary),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                (p.shift?.code ?? 'Ca') +
                                    (p.shift?.timeText.isNotEmpty == true
                                        ? ' • ${p.shift!.timeText}'
                                        : ''),
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                            ),
                            Text(
                              p.locked ? 'Đã duyệt' : 'Chờ duyệt',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: p.locked
                                    ? AppColors.success
                                    : AppColors.warning,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: _openAttendance,
            icon: const Icon(Icons.camera_alt_outlined, size: 18),
            label: const Text('Chấm công cửa hàng này'),
          ),
        ),
      ],
    );
  }

  // ───────────────────────── ẢNH TỔNG QUAN ─────────────────────────
  List<String> _overviewPhotos() {
    final urls = <String>[];
    for (final p in _plans) {
      final u = (p.previewImage ?? '').trim();
      if (u.isNotEmpty) urls.add(u);
    }
    for (final r in _records) {
      final u = r.photo.trim();
      if (u.isNotEmpty) urls.add(u);
    }
    return urls.toSet().toList();
  }

  Widget _photosTab() {
    final urls = _overviewPhotos();
    if (urls.isEmpty) {
      return const EmptyView(
        message: 'Chưa có ảnh tổng quan cho cửa hàng này',
        icon: Icons.photo_library_outlined,
      );
    }
    return GridView.builder(
      padding: const EdgeInsets.all(12),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
      ),
      itemCount: urls.length,
      itemBuilder: (_, i) {
        final url = urls[i];
        return InkWell(
          borderRadius: BorderRadius.circular(9),
          onTap: () => PhotoViewerPage.open(context,
              imageUrl: url, title: 'Ảnh tổng quan'),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(9),
            child: Image.network(
              url,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => Container(
                color: const Color(0xFFF0F3F5),
                child: const Icon(Icons.broken_image_outlined,
                    size: 22, color: AppColors.textSecondary),
              ),
            ),
          ),
        );
      },
    );
  }

  // ───────────────────────── CÔNG VIỆC ─────────────────────────
  Widget _workTab() {
    final done = _records.length;
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        SectionCard(
          title: 'Danh sách công việc',
          trailing: Text(
            '${_plans.length} việc',
            style: const TextStyle(
                fontSize: 11.5,
                color: AppColors.textSecondary,
                fontWeight: FontWeight.w600),
          ),
          child: _plans.isEmpty
              ? const Padding(
                  padding: EdgeInsets.symmetric(vertical: 6),
                  child: Text(
                    'Hôm nay chưa có công việc nào được giao',
                    style:
                        TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
                  ),
                )
              : Column(
                  children: [
                    for (final p in _plans)
                      Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF7F9FA),
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 30,
                              height: 30,
                              decoration: BoxDecoration(
                                color: AppColors.primaryLight,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Icon(Icons.task_alt,
                                  size: 17, color: AppColors.primary),
                            ),
                            const SizedBox(width: 9),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    (p.shift?.code ?? 'Công việc') +
                                        (p.shift?.timeText.isNotEmpty == true
                                            ? ' • ${p.shift!.timeText}'
                                            : ''),
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Ngày ${DateFormat('dd/MM/yyyy').format(p.date)}'
                                    ' • ${p.shopName.isEmpty ? p.shopCode : p.shopName}',
                                    style: const TextStyle(
                                        fontSize: 11.5,
                                        color: AppColors.textSecondary),
                                  ),
                                  if ((p.note ?? '').trim().isNotEmpty) ...[
                                    const SizedBox(height: 3),
                                    Text(
                                      p.note!.trim(),
                                      style: const TextStyle(
                                          fontSize: 11.5,
                                          color: AppColors.textSecondary),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AttendanceSlots(
                records: _records,
                onTapEmpty: (_) => _openAttendance(),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _openAttendance,
                      child: const Text('Chấm công vào'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: _openAttendance,
                      child: const Text('Chấm công ra'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'Hôm nay đã chấm $done/4 lần',
                style: const TextStyle(
                    fontSize: 11, color: AppColors.textSecondary),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
