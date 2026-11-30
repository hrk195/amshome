import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/attendance_api.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import '../../widgets/photo_viewer.dart';
import 'explanation_sheet.dart';
import 'register_week_page.dart';

/// Màn hình "Lịch làm việc".
///
/// - Chế độ **Lịch 30 ngày**: bảng lịch theo tháng, ngày có vi phạm chưa
///   giải trình được tô đỏ (giống bản Android); bấm 1 ngày để xem cửa hàng,
///   ảnh chấm công và danh sách vi phạm của ngày đó.
/// - Chế độ **Danh sách tuần**: giữ nguyên danh sách lịch đã đăng ký theo tuần.
class WorkSchedulePage extends StatefulWidget {
  const WorkSchedulePage({super.key});

  @override
  State<WorkSchedulePage> createState() => _WorkSchedulePageState();
}

class _WorkSchedulePageState extends State<WorkSchedulePage> {
  static const _weekdays = [
    'Thứ 2',
    'Thứ 3',
    'Thứ 4',
    'Thứ 5',
    'Thứ 6',
    'Thứ 7',
    'Chủ nhật',
  ];

  static const _weekdaysShort = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];

  bool _calendarMode = true;

  // ── Lịch tháng ────────────────────────────────────────────────────────
  late DateTime _month;
  late DateTime _selected;
  MonthAtd? _monthData;
  bool _loadingMonth = true;
  String? _monthError;

  // ── Danh sách tuần ────────────────────────────────────────────────────
  late DateTime _weekStart;
  List<PlanItem> _plans = [];
  Map<String, String> _notes = {};
  bool _loading = true;
  bool _loadingNotes = false;
  int? _latestPlanDate;
  String? _error;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _month = DateTime(now.year, now.month, 1);
    _selected = DateTime(now.year, now.month, now.day);
    _weekStart =
        DateTime(now.year, now.month, now.day).subtract(Duration(days: now.weekday - 1));
    _loadMonth();
    _loadWeek();
  }

  DateTime get _weekEnd => _weekStart.add(const Duration(days: 6));

  // ══ Dữ liệu ═══════════════════════════════════════════════════════════

  Future<void> _loadMonth() async {
    setState(() {
      _loadingMonth = true;
      _monthError = null;
    });
    try {
      final data = await AttendanceApi.monthData(_month);
      if (!mounted) return;
      setState(() {
        _monthData = data;
        _loadingMonth = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingMonth = false;
        _monthError = shortError(e);
      });
    }
  }

  Future<void> _loadWeek() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final plans = await AttendanceApi.plansForRange(_weekStart, _weekEnd);
      if (!mounted) return;
      setState(() {
        _plans = plans;
        _loading = false;
      });
      _loadNotes();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = shortError(e);
      });
    }
  }

  /// Mục đích làm việc ("Off tuần", "Nghỉ phép"...) chỉ có trong chi tiết đăng ký.
  Future<void> _loadNotes() async {
    if (_loadingNotes) return;
    setState(() => _loadingNotes = true);
    try {
      final meta = await AttendanceApi.planMeta();
      if (!mounted) return;
      setState(() {
        _notes = meta.notes;
        _latestPlanDate = meta.latestPlanDate;
        _loadingNotes = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingNotes = false);
    }
  }

  void _shiftWeek(int delta) {
    setState(() {
      _weekStart = _weekStart.add(Duration(days: 7 * delta));
      _plans = [];
    });
    _loadWeek();
  }

  void _shiftMonth(int delta) {
    final next = DateTime(_month.year, _month.month + delta, 1);
    setState(() {
      _month = next;
      _monthData = null;
      _selected = next;
    });
    _loadMonth();
  }

  Future<void> _refresh() async {
    if (_calendarMode) {
      await _loadMonth();
    } else {
      await _loadWeek();
    }
  }

  Future<void> _openRegister() async {
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => RegisterWeekPage(weekStart: _weekStart)),
    );
    if (created == true) {
      _loadWeek();
      _loadMonth();
    }
  }

  // ══ Build ═════════════════════════════════════════════════════════════

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Lịch làm việc'),
        actions: [
          IconButton(
            tooltip: 'Đăng ký lịch',
            onPressed: _openRegister,
            icon: const Icon(Icons.edit_calendar_outlined),
          ),
          IconButton(
            tooltip: 'Tải lại',
            onPressed: _refresh,
            icon: const Icon(Icons.refresh, size: 20),
          ),
        ],
      ),
      body: Column(
        children: [
          _modeToggle(),
          Expanded(
            child: _calendarMode ? _calendarView() : _weekView(),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openRegister,
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Đăng ký lịch'),
      ),
    );
  }

  Widget _modeToggle() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: const Color(0xFFF0F3F5),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            Expanded(
              child: _toggleButton(
                'Lịch 30 ngày',
                Icons.calendar_month_outlined,
                _calendarMode,
                () => setState(() => _calendarMode = true),
              ),
            ),
            Expanded(
              child: _toggleButton(
                'Danh sách tuần',
                Icons.view_list_outlined,
                !_calendarMode,
                () => setState(() => _calendarMode = false),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _toggleButton(
      String label, IconData icon, bool active, VoidCallback onTap) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          color: active ? AppColors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon,
                size: 16,
                color: active ? Colors.white : AppColors.textSecondary),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: active ? Colors.white : AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ══ Lịch 30 ngày ══════════════════════════════════════════════════════

  Widget _calendarView() {
    return RefreshIndicator(
      onRefresh: _loadMonth,
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          _monthHeader(),
          const SizedBox(height: 8),
          _calendarGrid(),
          const SizedBox(height: 8),
          _legend(),
          const SizedBox(height: 12),
          if (_loadingMonth)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 40),
              child: LoadingView(message: 'Đang tải bảng công...'),
            )
          else if (_monthError != null)
            Column(
              children: [
                EmptyView(
                  message: 'Không tải được bảng công.\n$_monthError',
                  icon: Icons.cloud_off_outlined,
                ),
                const SizedBox(height: 10),
                OutlinedButton(onPressed: _loadMonth, child: const Text('Thử lại')),
              ],
            )
          else
            _dayDetail(),
          const SizedBox(height: 80),
        ],
      ),
    );
  }

  Widget _monthHeader() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          IconButton(
            onPressed: () => _shiftMonth(-1),
            icon: const Icon(Icons.chevron_left),
          ),
          Expanded(
            child: Column(
              children: [
                Text(
                  'Tháng ${_month.month} ${_month.year}',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _monthSummaryText(),
                  style: const TextStyle(
                      fontSize: 11.5, color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () => _shiftMonth(1),
            icon: const Icon(Icons.chevron_right),
          ),
        ],
      ),
    );
  }

  String _monthSummaryText() {
    final data = _monthData;
    if (data == null) return 'Bảng công theo tháng';
    final pending = data.pendingViolations;
    if (pending == 0) return '${data.plans.length} ca làm việc • không có vi phạm';
    return '${data.plans.length} ca làm việc • $pending vi phạm chưa giải trình';
  }

  Widget _calendarGrid() {
    final first = DateTime(_month.year, _month.month, 1);
    final daysInMonth = DateTime(_month.year, _month.month + 1, 0).day;
    final leading = first.weekday - 1; // Thứ 2 = 0
    final totalCells = ((leading + daysInMonth) / 7).ceil() * 7;
    final today = DateTime.now();
    final todayInt = dateToInt(today);
    final data = _monthData;

    return Container(
      padding: const EdgeInsets.fromLTRB(6, 8, 6, 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Row(
            children: _weekdaysShort
                .map((d) => Expanded(
                      child: Center(
                        child: Text(
                          d,
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                    ))
                .toList(),
          ),
          const SizedBox(height: 6),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            padding: EdgeInsets.zero,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              mainAxisSpacing: 3,
              crossAxisSpacing: 3,
              childAspectRatio: 0.86,
            ),
            itemCount: totalCells,
            itemBuilder: (context, index) {
              final dayNumber = index - leading + 1;
              if (dayNumber < 1 || dayNumber > daysInMonth) {
                return const SizedBox.shrink();
              }
              final date = DateTime(_month.year, _month.month, dayNumber);
              final intKey = dateToInt(date);
              final dayPlans = data?.plansOn(date) ?? const <PlanItem>[];
              final shops = dayPlans.map((p) => p.shopId).toSet().length;
              final violations =
                  data?.violationsOn(date).where((v) => v.pending).length ?? 0;
              final hasViolation = violations > 0;
              final isToday = intKey == todayInt;
              final isSelected = intKey == dateToInt(_selected);
              final hasData = shops > 0 || hasViolation;

              Color bg = Colors.transparent;
              Color dayColor = AppColors.textPrimary;
              if (hasViolation) bg = const Color(0xFFFFF1EF);
              if (isToday) {
                bg = AppColors.primary;
                dayColor = Colors.white;
              }

              return InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => setState(() => _selected = date),
                child: Container(
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: BorderRadius.circular(8),
                    border: isSelected && !isToday
                        ? Border.all(color: AppColors.primary, width: 1.4)
                        : (isToday
                            ? Border.all(color: AppColors.primaryDark, width: 1.4)
                            : null),
                  ),
                  padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        '$dayNumber',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight:
                              isToday || isSelected ? FontWeight.w800 : FontWeight.w600,
                          color: dayColor,
                        ),
                      ),
                      const SizedBox(height: 2),
                      if (hasData)
                        Text(
                          '$shops CH',
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.clip,
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w600,
                            color: hasViolation
                                ? AppColors.danger
                                : AppColors.textSecondary,
                            decoration:
                                hasViolation ? TextDecoration.underline : null,
                            decorationColor: AppColors.danger,
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _legend() {
    return Row(
      children: [
        _legendDot(AppColors.primary, 'Hôm nay'),
        const SizedBox(width: 14),
        _legendDot(AppColors.danger, 'Ngày có vi phạm'),
        const SizedBox(width: 14),
        _legendDot(AppColors.textSecondary, 'CH: cửa hàng'),
      ],
    );
  }

  Widget _legendDot(Color color, String label) {
    return Row(
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(label,
            style:
                const TextStyle(fontSize: 10.5, color: AppColors.textSecondary)),
      ],
    );
  }

  Widget _dayDetail() {
    final data = _monthData;
    if (data == null) return const SizedBox.shrink();
    final date = _selected;
    final plans = data.plansOn(date);
    final records = data.recordsOn(date);
    final violations = data.violationsOn(date);

    if (plans.isEmpty && records.isEmpty && violations.isEmpty) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            const Icon(Icons.event_busy_outlined,
                size: 36, color: AppColors.textSecondary),
            const SizedBox(height: 8),
            Text(
              'Ngày ${DateFormat('dd/MM/yyyy').format(date)} chưa có lịch hoặc chấm công',
              textAlign: TextAlign.center,
              style: const TextStyle(
                  fontSize: 13, color: AppColors.textSecondary),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _dayHeaderCard(date, records),
        const SizedBox(height: 10),
        if (plans.isNotEmpty) ...[
          const _SectionTitle('Thông tin cửa hàng'),
          const SizedBox(height: 6),
          ...plans.map(_planCard),
          const SizedBox(height: 4),
        ],
        if (records.isNotEmpty) ...[
          const SizedBox(height: 6),
          const _SectionTitle('Ảnh chấm công'),
          const SizedBox(height: 6),
          _photoStrip(records),
          const SizedBox(height: 4),
        ],
        if (violations.isNotEmpty) ...[
          const SizedBox(height: 6),
          _violationCard(violations),
        ],
      ],
    );
  }

  Widget _dayHeaderCard(DateTime date, List<AtdRecord> records) {
    final weekday = _weekdays[(date.weekday - 1).clamp(0, 6)];
    final isToday = dateToInt(date) == dateToInt(DateTime.now());
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: isToday ? AppColors.primary : AppColors.primaryLight,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Center(
              child: Text(
                '${date.day}',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: isToday ? Colors.white : AppColors.primary,
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$weekday, ${DateFormat('dd/MM/yyyy').format(date)}',
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  records.isEmpty
                      ? 'Chưa có lần chấm công nào'
                      : '${records.length} lần chấm công',
                  style: const TextStyle(
                      fontSize: 12, color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
          if (isToday)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: AppColors.primaryLight,
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Text(
                'Hôm nay',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primary,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _photoStrip(List<AtdRecord> records) {
    return SizedBox(
      height: 122,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: records.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final r = records[i];
          final time = r.atdTime == null
              ? ''
              : DateFormat('HH:mm:ss').format(r.atdTime!);
          return SizedBox(
            width: 92,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: r.photo.isEmpty
                      ? null
                      : () => PhotoViewerPage.open(
                            context,
                            imageUrl: r.photo,
                            title: r.isCheckIn
                                ? 'Chấm công vào • $time'
                                : 'Chấm công ra • $time',
                          ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: r.photo.isEmpty
                      ? Container(
                          width: 92,
                          height: 84,
                          color: const Color(0xFFF0F3F5),
                          child: const Icon(Icons.image_not_supported_outlined,
                              size: 22, color: AppColors.textSecondary),
                        )
                      : Image.network(
                          r.photo,
                          width: 92,
                          height: 84,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Container(
                            width: 92,
                            height: 84,
                            color: const Color(0xFFF0F3F5),
                            child: const Icon(Icons.broken_image_outlined,
                                size: 22, color: AppColors.textSecondary),
                          ),
                        ),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  r.isCheckIn ? 'Vào • $time' : 'Ra • $time',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: r.isCheckIn ? AppColors.success : AppColors.warning,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _violationCard(List<ViolationItem> violations) {
    final pending = violations.where((v) => v.pending).toList();
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.danger.withOpacity(0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.report_gmailerrorred_outlined,
                  size: 18, color: AppColors.danger),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'Yêu cầu giải trình',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              if (pending.isNotEmpty)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFE9E6),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '${pending.length} chưa giải trình',
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.danger,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          ...violations.map((v) => Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      v.pending
                          ? Icons.error_outline
                          : Icons.check_circle_outline,
                      size: 15,
                      color:
                          v.pending ? AppColors.danger : AppColors.success,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        v.requestNote.isEmpty
                            ? 'Vi phạm chấm công'
                            : v.requestNote,
                        style: const TextStyle(
                            fontSize: 12.5, color: AppColors.textPrimary),
                      ),
                    ),
                    Text(
                      v.statusName,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color:
                            v.pending ? AppColors.danger : AppColors.success,
                      ),
                    ),
                  ],
                ),
              )),
          if (pending.isNotEmpty) ...[
            const SizedBox(height: 4),
            OutlinedButton.icon(
              onPressed: () async {
                final ok = await showExplanationSheet(
                  context,
                  violations: pending,
                  shopName: pending.first.shopName ??
                      (_monthData?.plansOn(_selected).isNotEmpty ?? false
                          ? _monthData!.plansOn(_selected).first.shopName
                          : null),
                );
                if (ok == true) {
                  _loadMonth();
                  _toast('Đã gửi yêu cầu giải trình');
                }
              },
              icon: const Icon(Icons.edit_note, size: 18),
              label: const Text('Gửi giải trình'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.danger,
                side: const BorderSide(color: AppColors.danger),
                minimumSize: const Size.fromHeight(42),
              ),
            ),
          ],
        ],
      ),
    );
  }

  void _toast(String msg) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  // ══ Danh sách tuần (giữ nguyên) ════════════════════════════════════════

  Widget _weekView() {
    final daysWithPlan = <int>{for (final p in _plans) p.planDate}.length;
    final todayInt = dateToInt(DateTime.now());

    return RefreshIndicator(
      onRefresh: _loadWeek,
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          _weekHeader(),
          const SizedBox(height: 10),
          _summary(daysWithPlan, todayInt),
          if (!_loading && _plans.isEmpty && _latestPlanDate != null)
            _latestBanner(),
          const SizedBox(height: 12),
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 50),
              child: LoadingView(message: 'Đang tải lịch làm việc...'),
            )
          else if (_error != null)
            _errorView()
          else if (_plans.isEmpty)
            _emptyView()
          else
            ..._buildPlanList(todayInt),
          const SizedBox(height: 80),
        ],
      ),
    );
  }

  Widget _weekHeader() {
    String two(int v) => v.toString().padLeft(2, '0');
    final label =
        '${two(_weekStart.day)}/${two(_weekStart.month)} - ${two(_weekEnd.day)}/${two(_weekEnd.month)}/${_weekEnd.year}';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          IconButton(
            onPressed: () => _shiftWeek(-1),
            icon: const Icon(Icons.chevron_left),
          ),
          Expanded(
            child: Column(
              children: [
                Text(
                  label,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                const Text(
                  'Tuần làm việc',
                  style:
                      TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () => _shiftWeek(1),
            icon: const Icon(Icons.chevron_right),
          ),
        ],
      ),
    );
  }

  Widget _summary(int daysWithPlan, int todayInt) {
    final totalShifts =
        _plans.where((p) => !(p.shift?.isOff ?? false)).length;
    final offDays = _plans.where((p) => p.shift?.isOff ?? false).length;
    return Row(
      children: [
        Expanded(
          child: _stat('$daysWithPlan', 'Ngày có lịch', AppColors.primary),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _stat('$totalShifts', 'Ca làm việc', AppColors.success),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _stat('$offDays', 'Ngày nghỉ', AppColors.warning),
        ),
      ],
    );
  }

  Widget _stat(String value, String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style:
                const TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }

  /// Tuần hiện tại trống nhưng tài khoản đã từng đăng ký lịch -> chỉ ra tuần gần nhất.
  Widget _latestBanner() {
    final latest = _latestPlanDate!;
    final d = intToDate(latest);
    final weekStart = d.subtract(Duration(days: d.weekday - 1));
    if (!weekStart.isBefore(_weekStart)) return const SizedBox.shrink();
    String two(int v) => v.toString().padLeft(2, '0');
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFFEFF7FD),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.primary.withOpacity(0.25)),
        ),
        child: Row(
          children: [
            const Icon(Icons.history, size: 18, color: AppColors.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Tuần này chưa có lịch. Lịch gần nhất: '
                '${two(d.day)}/${two(d.month)}/${d.year}',
                style: const TextStyle(
                    fontSize: 12.5, color: AppColors.textPrimary),
              ),
            ),
            TextButton(
              onPressed: () {
                setState(() {
                  _weekStart = weekStart;
                  _plans = [];
                });
                _loadWeek();
              },
              child: const Text('Xem tuần đó', style: TextStyle(fontSize: 12.5)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _errorView() {
    return Column(
      children: [
        EmptyView(
          message: 'Không tải được lịch làm việc.\n$_error',
          icon: Icons.cloud_off_outlined,
        ),
        const SizedBox(height: 10),
        OutlinedButton(
          onPressed: _loadWeek,
          child: const Text('Thử lại'),
        ),
      ],
    );
  }

  Widget _emptyView() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 34),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          const Icon(Icons.event_busy_outlined,
              size: 42, color: AppColors.textSecondary),
          const SizedBox(height: 10),
          const Text(
            'Tuần này chưa có lịch làm việc',
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Bấm "Đăng ký lịch" để đăng ký ca làm việc theo tuần.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 14),
          ElevatedButton.icon(
            onPressed: _openRegister,
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Đăng ký lịch'),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildPlanList(int todayInt) {
    final grouped = <int, List<PlanItem>>{};
    for (final p in _plans) {
      grouped.putIfAbsent(p.planDate, () => []).add(p);
    }
    final days = grouped.keys.toList()..sort();

    return days.map((day) {
      final items = grouped[day]!;
      final date = intToDate(day);
      final weekday = _weekdays[(date.weekday - 1).clamp(0, 6)];
      final isToday = day == todayInt;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 7),
            child: Row(
              children: [
                Text(
                  '$weekday, ${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: isToday ? AppColors.primary : AppColors.textSecondary,
                  ),
                ),
                if (isToday) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppColors.primaryLight,
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: const Text(
                      'Hôm nay',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          ...items.map(_planCard),
          const SizedBox(height: 2),
        ],
      );
    }).toList();
  }

  Widget _planCard(PlanItem p) {
    final shift = p.shift;
    final note = AttendanceApi.noteFor(p, _notes) ?? p.note;
    final off = shift?.isOff ?? false;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: off ? const Color(0xFFF3F5F7) : AppColors.primaryLight,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(
                    off ? Icons.hotel_outlined : Icons.storefront,
                    size: 20,
                    color: off ? AppColors.textSecondary : AppColors.primary,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        p.shopName.isEmpty ? p.shopCode : p.shopName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      if (p.shopAddress.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          p.shopAddress,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (p.locked)
                  const Padding(
                    padding: EdgeInsets.only(left: 6),
                    child: Icon(Icons.lock_outline,
                        size: 16, color: AppColors.textSecondary),
                  ),
              ],
            ),
            const SizedBox(height: 9),
            Row(
              children: [
                _chip(
                  off ? 'OFF' : (shift?.code ?? 'Chưa có ca'),
                  off ? AppColors.textSecondary : AppColors.primary,
                  off ? const Color(0xFFF0F2F4) : AppColors.primaryLight,
                ),
                if (shift != null && shift.timeText.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  const Icon(Icons.schedule,
                      size: 14, color: AppColors.textSecondary),
                  const SizedBox(width: 4),
                  Text(
                    shift.timeText,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.textSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
            if (note != null && note.trim().isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFFF7F9FA),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.flag_outlined,
                        size: 14, color: AppColors.textSecondary),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Mục đích: ${note.trim()}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _chip(String text, Color fg, Color bg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(7),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String text;

  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 2),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          color: AppColors.textSecondary,
        ),
      ),
    );
  }
}
