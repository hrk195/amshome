import 'package:flutter/material.dart';

import '../../core/attendance_api.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';

/// Đăng ký lịch làm việc theo tuần — gửi thẳng lên PrcRegisterWorkingplan
/// với đúng payload của hệ thống (project_id / prc_id / step_id / action_id / data).
class RegisterWeekPage extends StatefulWidget {
  final DateTime weekStart;

  const RegisterWeekPage({super.key, required this.weekStart});

  @override
  State<RegisterWeekPage> createState() => _RegisterWeekPageState();
}

class _RegisterWeekPageState extends State<RegisterWeekPage> {
  late DateTime _weekStart;

  List<StoreItem> _stores = [];
  RegisterConfig? _config;
  StoreItem? _shop;
  final Set<int> _days = {0, 1, 2, 3, 4};
  final Map<int, int> _dayShift = {};

  bool _loading = true;
  bool _submitting = false;
  String? _error;

  static const _weekdays = [
    'Thứ 2',
    'Thứ 3',
    'Thứ 4',
    'Thứ 5',
    'Thứ 6',
    'Thứ 7',
    'Chủ nhật',
  ];

  @override
  void initState() {
    super.initState();
    _weekStart = widget.weekStart;
    _load();
  }

  DateTime get _weekEnd => _weekStart.add(const Duration(days: 6));

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        AttendanceApi.stores(),
        AttendanceApi.registerConfig(),
      ]);
      if (!mounted) return;
      final stores = results[0] as List<StoreItem>;
      final config = results[1] as RegisterConfig?;
      setState(() {
        _stores = stores;
        _config = config;
        _shop = stores.isNotEmpty ? stores.first : null;
        _loading = false;
        _error = config == null
            ? 'Tài khoản của bạn chưa được cấu hình quy trình đăng ký lịch.'
            : null;
      });
      _applyDefaultShift();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = shortError(e);
      });
    }
  }

  List<ShiftItem> get _shopShifts {
    final cfg = _config;
    final shop = _shop;
    if (cfg == null) return [];
    if (shop == null || shop.shiftIds.isEmpty) return cfg.shifts;
    final allowed =
        cfg.shifts.where((s) => shop.shiftIds.contains(s.shiftId)).toList();
    return allowed.isEmpty ? cfg.shifts : allowed;
  }

  void _applyDefaultShift() {
    final shifts = _shopShifts.where((s) => !s.isOff).toList();
    if (shifts.isEmpty) return;
    for (var i = 0; i < 7; i++) {
      _dayShift.putIfAbsent(i, () => shifts.first.shiftId);
    }
    if (mounted) setState(() {});
  }

  ShiftItem? _firstShift() => _shopShifts.isEmpty ? null : _shopShifts.first;

  ShiftItem? _shiftOf(int weekday) {
    final id = _dayShift[weekday];
    if (id == null) return null;
    for (final s in _shopShifts) {
      if (s.shiftId == id) return s;
    }
    return null;
  }

  DateTime _dateOf(int weekday) =>
      _weekStart.add(Duration(days: weekday));

  Set<int> get _effectiveDays =>
      _days.where((w) => !_isPast(w)).toSet();

  bool _isPast(int weekday) {
    final d = _dateOf(weekday);
    final today = DateTime.now();
    final t = DateTime(today.year, today.month, today.day);
    return d.isBefore(t);
  }

  Future<void> _pickShop() async {
    if (_stores.isEmpty) return;
    final picked = await showModalBottomSheet<StoreItem>(
      context: context,
      showDragHandle: true,
      builder: (_) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 18),
        children: _stores
            .map((s) => ListTile(
                  leading: const Icon(Icons.storefront_outlined,
                      color: AppColors.primary),
                  title: Text(
                    s.shopName.isEmpty ? s.shopCode : s.shopName,
                    style: const TextStyle(fontSize: 14.5),
                  ),
                  subtitle: Text(
                    [s.shopCode, s.shopAddress]
                        .where((e) => e.isNotEmpty)
                        .join(' • '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12),
                  ),
                  onTap: () => Navigator.pop(context, s),
                ))
            .toList(),
      ),
    );
    if (picked != null && mounted) {
      setState(() {
        _shop = picked;
        _dayShift.clear();
      });
      _applyDefaultShift();
    }
  }

  Future<void> _pickShift(int weekday) async {
    final shifts = _shopShifts;
    if (shifts.isEmpty) return;
    final picked = await showModalBottomSheet<ShiftItem>(
      context: context,
      showDragHandle: true,
      builder: (_) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 18),
        children: shifts
            .map((s) => ListTile(
                  dense: true,
                  title: Text(s.code,
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: s.note != null && s.note!.isNotEmpty
                      ? Text(s.note!, style: const TextStyle(fontSize: 12))
                      : null,
                  trailing: _dayShift[weekday] == s.shiftId
                      ? const Icon(Icons.check, color: AppColors.primary)
                      : null,
                  onTap: () => Navigator.pop(context, s),
                ))
            .toList(),
      ),
    );
    if (picked != null && mounted) {
      setState(() => _dayShift[weekday] = picked.shiftId);
    }
  }

  void _applyShiftToAll() {
    final base = _shiftOf(0) ?? _firstShift();
    if (base == null) return;
    setState(() {
      for (var i = 0; i < 7; i++) {
        _dayShift[i] = base.shiftId;
      }
    });
  }

  Future<void> _submit() async {
    final cfg = _config;
    final shop = _shop;
    if (cfg == null || shop == null) return;
    final days = _effectiveDays;
    if (days.isEmpty) {
      _toast('Chọn ít nhất một ngày làm việc (ngày đã qua không đăng ký được).');
      return;
    }
    final rows = <Map<String, dynamic>>[];
    for (final w in days.toList()..sort()) {
      final shift = _shiftOf(w) ?? _firstShift();
      if (shift == null) {
        _toast('Ngày ${_weekdays[w]} chưa chọn ca làm việc.');
        return;
      }
      rows.add(AttendanceApi.planRow(
        shopId: shop.shopId,
        date: _dateOf(w),
        shiftId: shift.shiftId,
      ));
    }

    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Xác nhận đăng ký'),
        content: Text(
          'Đăng ký ${rows.length} ngày cho cửa hàng '
          '"${shop.shopName.isEmpty ? shop.shopCode : shop.shopName}"?\n'
          'Sau khi gửi, lịch sẽ chờ quản lý duyệt.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Huỷ'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Gửi đăng ký'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    setState(() => _submitting = true);
    final res = await AttendanceApi.registerPlans(
      prcId: cfg.prcId,
      stepId: cfg.stepId,
      rows: rows,
    );
    if (!mounted) return;
    setState(() => _submitting = false);

    if (res.ok) {
      await showDialog<void>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('Đã gửi đăng ký'),
          content: Text(
            'Hệ thống đã tạo yêu cầu đăng ký lịch (${rows.length} ngày).\n'
            'Quản lý duyệt xong lịch sẽ hiện trong mục Lịch làm việc.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Đóng'),
            ),
          ],
        ),
      );
      if (mounted) Navigator.of(context).pop(true);
    } else {
      _toast(res.message.isNotEmpty ? res.message : 'Gửi đăng ký thất bại.');
    }
  }

  void _toast(String msg) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    String two(int v) => v.toString().padLeft(2, '0');
    return Scaffold(
      appBar: AppBar(title: const Text('Đăng ký lịch làm việc')),
      body: _loading
          ? const LoadingView(message: 'Đang lấy dữ liệu cửa hàng & ca...')
          : ListView(
              padding: const EdgeInsets.all(12),
              children: [
                _weekCard(),
                const SizedBox(height: 10),
                if (_error != null) _errorCard(),
                if (_error == null) ...[
                  AppPickField(
                    label: 'Cửa hàng',
                    hint: 'Chọn cửa hàng',
                    value: _shop == null
                        ? null
                        : (_shop!.shopName.isEmpty
                            ? _shop!.shopCode
                            : _shop!.shopName),
                    onTap: _pickShop,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Chọn ngày & ca làm việc',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: _applyShiftToAll,
                        icon: const Icon(Icons.copy_all_outlined, size: 16),
                        label: const Text('Áp dụng tất cả',
                            style: TextStyle(fontSize: 12)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  ...List.generate(7, _dayRow),
                  const SizedBox(height: 14),
                  Text(
                    'Tổng: ${_effectiveDays.length} ngày • Quy trình: ${_config?.processName ?? ''}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton(
                    onPressed: _submitting ? null : _submit,
                    child: _submitting
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                                strokeWidth: 2.2, color: Colors.white),
                          )
                        : Text('Gửi đăng ký (${_effectiveDays.length} ngày)'),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Tuần ${two(_weekStart.day)}/${two(_weekStart.month)} - '
                    '${two(_weekEnd.day)}/${two(_weekEnd.month)}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontSize: 12, color: AppColors.textSecondary),
                  ),
                ],
                const SizedBox(height: 24),
              ],
            ),
    );
  }

  Widget _weekCard() {
    String two(int v) => v.toString().padLeft(2, '0');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          IconButton(
            onPressed: () {
              setState(() {
                _weekStart = _weekStart.subtract(const Duration(days: 7));
                _dayShift.clear();
              });
              _applyDefaultShift();
            },
            icon: const Icon(Icons.chevron_left),
          ),
          Expanded(
            child: Text(
              'Tuần ${two(_weekStart.day)}/${two(_weekStart.month)} - '
              '${two(_weekEnd.day)}/${two(_weekEnd.month)}/${_weekEnd.year}',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          IconButton(
            onPressed: () {
              setState(() {
                _weekStart = _weekStart.add(const Duration(days: 7));
                _dayShift.clear();
              });
              _applyDefaultShift();
            },
            icon: const Icon(Icons.chevron_right),
          ),
        ],
      ),
    );
  }

  Widget _errorCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          const Icon(Icons.info_outline, color: AppColors.warning, size: 34),
          const SizedBox(height: 8),
          Text(
            _error!,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, color: AppColors.textPrimary),
          ),
          const SizedBox(height: 12),
          OutlinedButton(onPressed: _load, child: const Text('Thử lại')),
        ],
      ),
    );
  }

  Widget _dayRow(int weekday) {
    final date = _dateOf(weekday);
    final past = _isPast(weekday);
    final selected = _days.contains(weekday) && !past;
    final shift = _shiftOf(weekday);
    String two(int v) => v.toString().padLeft(2, '0');

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? AppColors.primary.withOpacity(0.35) : Colors.transparent,
          ),
        ),
        child: Row(
          children: [
            Checkbox(
              value: selected,
              onChanged: past
                  ? null
                  : (v) {
                      setState(() {
                        if (v == true) {
                          _days.add(weekday);
                        } else {
                          _days.remove(weekday);
                        }
                      });
                    },
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${_weekdays[weekday]} • ${two(date.day)}/${two(date.month)}',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: past ? AppColors.textSecondary : AppColors.textPrimary,
                    ),
                  ),
                  if (past)
                    const Text(
                      'Ngày đã qua',
                      style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
                    ),
                ],
              ),
            ),
            InkWell(
              onTap: past ? null : () => _pickShift(weekday),
              borderRadius: BorderRadius.circular(8),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: selected ? AppColors.primaryLight : const Color(0xFFF3F5F7),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    Text(
                      shift?.code ?? 'Chọn ca',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: selected ? AppColors.primary : AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(Icons.expand_more,
                        size: 16,
                        color: selected ? AppColors.primary : AppColors.textSecondary),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
