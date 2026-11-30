import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/api_client.dart';
import '../../core/attendance_api.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import '../schedule/explanation_sheet.dart';

/// "Xem yêu cầu" — 2 tab giống bản Android:
/// 1. Danh sách yêu cầu (đơn từ đã gửi + trạng thái duyệt)
/// 2. Vi phạm giải trình (các tháng còn vi phạm chưa giải trình)
class RequestsPage extends StatefulWidget {
  const RequestsPage({super.key});

  @override
  State<RequestsPage> createState() => _RequestsPageState();
}

class _RequestsPageState extends State<RequestsPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tab;

  List<RequestItem> _requests = [];
  bool _loadingRequests = true;
  String? _requestsError;

  /// Tháng -> dữ liệu bảng công (chỉ giữ tháng có vi phạm).
  final Map<String, MonthAtd> _months = {};
  bool _loadingMonths = true;
  String? _monthsError;

  @override
  void initState() {
    super.initState();
    _tab = TabController(length: 2, vsync: this);
    _loadRequests();
    _loadMonths();
  }

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  Future<void> _loadRequests() async {
    setState(() {
      _loadingRequests = true;
      _requestsError = null;
    });
    try {
      final list = await AttendanceApi.requests();
      if (!mounted) return;
      setState(() {
        _requests = list;
        _loadingRequests = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingRequests = false;
        _requestsError = shortError(e);
      });
    }
  }

  Future<void> _loadMonths() async {
    setState(() {
      _loadingMonths = true;
      _monthsError = null;
    });
    try {
      final now = DateTime.now();
      final loaded = <String, MonthAtd>{};
      for (var i = 0; i < 3; i++) {
        final m = DateTime(now.year, now.month - i, 1);
        final data = await AttendanceApi.monthData(m);
        if (data.violations.isNotEmpty) {
          loaded['${m.year}-${m.month}'] = data;
        }
      }
      if (!mounted) return;
      setState(() {
        _months
          ..clear()
          ..addAll(loaded);
        _loadingMonths = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingMonths = false;
        _monthsError = shortError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Xem yêu cầu'),
        bottom: TabBar(
          controller: _tab,
          indicatorColor: Colors.white,
          indicatorWeight: 2.5,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          labelStyle:
              const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          unselectedLabelStyle: const TextStyle(fontSize: 13),
          tabs: const [
            Tab(text: 'Danh sách yêu cầu'),
            Tab(text: 'Vi phạm giải trình'),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Tải lại',
            onPressed: () {
              _loadRequests();
              _loadMonths();
            },
            icon: const Icon(Icons.refresh, size: 20),
          ),
        ],
      ),
      body: TabBarView(
        controller: _tab,
        children: [
          _requestsTab(),
          _violationsTab(),
        ],
      ),
    );
  }

  // ── Tab 1: danh sách yêu cầu ──────────────────────────────────────────

  Widget _requestsTab() {
    if (_loadingRequests) {
      return const Center(child: CircularProgressIndicator(strokeWidth: 2.4));
    }
    if (_requestsError != null) {
      return _errorView(_requestsError!, _loadRequests);
    }
    if (_requests.isEmpty) {
      return const EmptyView(
        message: 'Chưa có yêu cầu nào',
        icon: Icons.inbox_outlined,
      );
    }
    return RefreshIndicator(
      onRefresh: _loadRequests,
      child: ListView.separated(
        padding: const EdgeInsets.all(12),
        itemCount: _requests.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (context, i) => _requestCard(_requests[i]),
      ),
    );
  }

  Widget _requestCard(RequestItem r) {
    final color = r.approved
        ? AppColors.success
        : (r.rejected ? AppColors.danger : AppColors.warning);
    final created = r.createdDate == null
        ? ''
        : DateFormat('dd/MM/yyyy HH:mm').format(r.createdDate!);
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => _openRequestDetail(r),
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
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppColors.primaryLight,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    r.typeLabel,
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary,
                    ),
                  ),
                ),
                const Spacer(),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: color.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    r.status.isEmpty ? 'Đang xử lý' : r.status,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: color,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              r.processName.isEmpty ? r.typeLabel : r.processName,
              style: const TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                const Icon(Icons.access_time,
                    size: 13, color: AppColors.textSecondary),
                const SizedBox(width: 4),
                Text(
                  created,
                  style: const TextStyle(
                      fontSize: 11.5, color: AppColors.textSecondary),
                ),
                const Spacer(),
                if (r.totalStep > 0)
                  Text(
                    'Bước ${r.step}/${r.totalStep}',
                    style: const TextStyle(
                        fontSize: 11.5, color: AppColors.textSecondary),
                  ),
                const SizedBox(width: 2),
                const Icon(Icons.chevron_right,
                    size: 18, color: AppColors.textSecondary),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openRequestDetail(RequestItem r) async {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (_) => _RequestDetailSheet(request: r),
    );
  }

  // ── Tab 2: vi phạm giải trình ─────────────────────────────────────────

  Widget _violationsTab() {
    if (_loadingMonths) {
      return const Center(child: CircularProgressIndicator(strokeWidth: 2.4));
    }
    if (_monthsError != null) {
      return _errorView(_monthsError!, _loadMonths);
    }
    if (_months.isEmpty) {
      return const EmptyView(
        message: 'Không có vi phạm nào cần giải trình',
        icon: Icons.verified_outlined,
      );
    }
    final keys = _months.keys.toList()
      ..sort((a, b) {
        final pa = a.split('-').map(int.parse).toList();
        final pb = b.split('-').map(int.parse).toList();
        final byYear = pb[0].compareTo(pa[0]);
        return byYear != 0 ? byYear : pb[1].compareTo(pa[1]);
      });
    return RefreshIndicator(
      onRefresh: _loadMonths,
      child: ListView.separated(
        padding: const EdgeInsets.all(12),
        itemCount: keys.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (context, i) {
          final key = keys[i];
          final data = _months[key]!;
          final month = int.parse(key.split('-')[1]);
          final year = int.parse(key.split('-')[0]);
          return _monthCard(month, year, data);
        },
      ),
    );
  }

  Widget _monthCard(int month, int year, MonthAtd data) {
    final pending = data.violations.where((v) => v.pending).length;
    final employee = ApiClient.I.employeeName ?? ApiClient.I.loginName ?? '';
    final code = ApiClient.I.employeeCode ?? '';
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () async {
        final changed = await Navigator.of(context).push<bool>(
          MaterialPageRoute(
            builder: (_) => _MonthViolationsPage(
              month: month,
              year: year,
            ),
          ),
        );
        if (changed == true) _loadMonths();
      },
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
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppColors.primaryLight,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Text(
                    '1/1',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary,
                    ),
                  ),
                ),
                const Spacer(),
                Text(
                  'Tháng $month - Năm $year',
                  style: const TextStyle(
                      fontSize: 11.5, color: AppColors.textSecondary),
                ),
              ],
            ),
            const SizedBox(height: 9),
            Row(
              children: [
                const Icon(Icons.person_search_outlined,
                    size: 18, color: AppColors.textPrimary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Nhân viên: ${code.isEmpty ? employee : '$code - $employee'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Text(
                  'Số lượng chưa giải trình $pending',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: pending > 0 ? AppColors.danger : AppColors.success,
                  ),
                ),
                const Spacer(),
                const Icon(Icons.chevron_right,
                    size: 18, color: AppColors.textSecondary),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _errorView(String message, Future<void> Function() retry) {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        EmptyView(message: message, icon: Icons.cloud_off_outlined),
        const SizedBox(height: 10),
        OutlinedButton(onPressed: retry, child: const Text('Thử lại')),
      ],
    );
  }
}

/// Danh sách vi phạm của 1 tháng, gom theo ngày.
class _MonthViolationsPage extends StatefulWidget {
  final int month;
  final int year;

  const _MonthViolationsPage({required this.month, required this.year});

  @override
  State<_MonthViolationsPage> createState() => _MonthViolationsPageState();
}

class _MonthViolationsPageState extends State<_MonthViolationsPage> {
  MonthAtd? _data;
  bool _loading = true;
  String? _error;
  bool _changed = false;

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
    try {
      final data =
          await AttendanceApi.monthData(DateTime(widget.year, widget.month, 1));
      if (!mounted) return;
      setState(() {
        _data = data;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = shortError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    final groups = <int, List<ViolationItem>>{};
    if (data != null) {
      for (final v in data.violations) {
        groups.putIfAbsent(v.reportDate, () => []).add(v);
      }
    }
    final days = groups.keys.toList()..sort((a, b) => b.compareTo(a));

    return PopScope(
      canPop: true,
      onPopInvoked: (_) {},
      child: Scaffold(
        appBar: AppBar(
          title: Text('Vi phạm tháng ${widget.month}/${widget.year}'),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => Navigator.pop(context, _changed),
          ),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator(strokeWidth: 2.4))
            : _error != null
                ? ListView(
                    padding: const EdgeInsets.all(12),
                    children: [
                      EmptyView(
                          message: _error!, icon: Icons.cloud_off_outlined),
                      const SizedBox(height: 10),
                      OutlinedButton(
                          onPressed: _load, child: const Text('Thử lại')),
                    ],
                  )
                : days.isEmpty
                    ? const EmptyView(
                        message: 'Không có vi phạm trong tháng này',
                        icon: Icons.verified_outlined,
                      )
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: ListView.separated(
                          padding: const EdgeInsets.all(12),
                          itemCount: days.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 10),
                          itemBuilder: (context, i) {
                            final day = days[i];
                            final items = groups[day]!;
                            return _dayCard(day, items, data!);
                          },
                        ),
                      ),
      ),
    );
  }

  Widget _dayCard(int day, List<ViolationItem> items, MonthAtd data) {
    final date = intToDate(day);
    final pending = items.where((v) => v.pending).toList();
    final plans = data.plansOn(date);
    final shopName = items.first.shopName ??
        (plans.isNotEmpty ? plans.first.shopName : null);
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                DateFormat('dd/MM/yyyy').format(date),
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(width: 8),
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
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: AppColors.danger,
                    ),
                  ),
                ),
              const Spacer(),
              if (shopName != null && shopName.isNotEmpty)
                Flexible(
                  child: Text(
                    shopName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 11.5, color: AppColors.textSecondary),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          ...items.map((v) => Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      v.pending
                          ? Icons.error_outline
                          : Icons.check_circle_outline,
                      size: 15,
                      color: v.pending ? AppColors.danger : AppColors.success,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        v.requestNote.isEmpty ? 'Vi phạm chấm công' : v.requestNote,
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
                  shopName: shopName,
                );
                if (ok == true) {
                  _changed = true;
                  await _load();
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
}

/// Bottom sheet chi tiết 1 yêu cầu (các bước duyệt).
class _RequestDetailSheet extends StatefulWidget {
  final RequestItem request;

  const _RequestDetailSheet({required this.request});

  @override
  State<_RequestDetailSheet> createState() => _RequestDetailSheetState();
}

class _RequestDetailSheetState extends State<_RequestDetailSheet> {
  Map<String, dynamic>? _detail;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await AttendanceApi.requestDetail(widget.request.requestId);
      if (!mounted) return;
      setState(() {
        _detail = d;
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

  @override
  Widget build(BuildContext context) {
    final r = widget.request;
    final steps = (_detail?['step'] is List)
        ? (_detail!['step'] as List).whereType<Map>().toList()
        : const <Map>[];
    final rows = (_detail?['detail'] is List)
        ? (_detail!['detail'] as List).whereType<Map>().toList()
        : const <Map>[];

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      maxChildSize: 0.92,
      minChildSize: 0.4,
      builder: (context, controller) => ListView(
        controller: controller,
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  r.processName.isEmpty ? r.typeLabel : r.processName,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              IconButton(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close, size: 20),
              ),
            ],
          ),
          const SizedBox(height: 4),
          KvRow(
            'Ngày gửi',
            r.createdDate == null
                ? '-'
                : DateFormat('dd/MM/yyyy HH:mm').format(r.createdDate!),
          ),
          KvRow('Trạng thái', r.status.isEmpty ? 'Đang xử lý' : r.status),
          KvRow('Loại yêu cầu', r.typeLabel),
          if (r.totalStep > 0) KvRow('Bước duyệt', '${r.step}/${r.totalStep}'),
          const SizedBox(height: 12),
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2.2)),
            )
          else if (_error != null)
            Text(_error!,
                style: const TextStyle(fontSize: 12.5, color: AppColors.danger))
          else ...[
            if (steps.isNotEmpty) ...[
              const Text(
                'Quá trình duyệt',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              ...steps.map((s) {
                final name = (s['step_name'] ??
                        s['name'] ??
                        s['action_name'] ??
                        'Bước duyệt')
                    .toString();
                final status =
                    (s['action_status_name'] ?? s['status_name'] ?? '').toString();
                final who = (s['employee_name'] ?? s['created_by_name'] ?? '')
                    .toString();
                final note = (s['note'] ?? '').toString();
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        margin: const EdgeInsets.only(top: 5),
                        decoration: const BoxDecoration(
                          color: AppColors.primary,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            if (status.isNotEmpty || who.isNotEmpty)
                              Text(
                                [status, who]
                                    .where((e) => e.isNotEmpty)
                                    .join(' • '),
                                style: const TextStyle(
                                    fontSize: 11.5,
                                    color: AppColors.textSecondary),
                              ),
                            if (note.isNotEmpty)
                              Text(
                                note,
                                style: const TextStyle(
                                    fontSize: 11.5,
                                    color: AppColors.textSecondary),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ],
            if (rows.isNotEmpty) ...[
              const SizedBox(height: 6),
              const Text(
                'Nội dung',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              ...rows.take(12).map((row) {
                final shop = (row['shop_name'] ?? '').toString();
                final date = (row['plan_date'] ?? row['report_date'] ?? '')
                    .toString();
                final note = (row['note'] ?? '').toString();
                final text = [
                  if (shop.isNotEmpty) shop,
                  if (date.isNotEmpty) date,
                  if (note.isNotEmpty) note,
                ].join(' • ');
                if (text.isEmpty) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    text,
                    style: const TextStyle(
                        fontSize: 12.5, color: AppColors.textPrimary),
                  ),
                );
              }),
            ],
            if (steps.isEmpty && rows.isEmpty)
              const Text(
                'Không có chi tiết kèm theo.',
                style:
                    TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
              ),
          ],
          const SizedBox(height: 20),
        ],
      ),
    );
  }
}
