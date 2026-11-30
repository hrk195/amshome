import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../core/api_client.dart';
import '../../core/attendance_api.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';

/// Báo cáo WhatsApp: tổng hợp lịch làm việc + giờ chấm công hôm nay
/// thành một đoạn văn bản để nhân viên copy gửi vào nhóm WhatsApp.
class WhatsappReportPage extends StatefulWidget {
  const WhatsappReportPage({super.key});

  @override
  State<WhatsappReportPage> createState() => _WhatsappReportPageState();
}

class _WhatsappReportPageState extends State<WhatsappReportPage> {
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
    try {
      final plans = await AttendanceApi.plansForDate(DateTime.now());
      final records = await AttendanceApi.recordsForDate(DateTime.now());
      if (!mounted) return;
      setState(() {
        _plans = plans;
        _records = records;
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

  String _reportText() {
    final now = DateTime.now();
    final b = StringBuffer()
      ..writeln('BÁO CÁO NGÀY ${DateFormat('dd/MM/yyyy').format(now)}')
      ..writeln('Nhân viên: ${ApiClient.I.employeeName ?? '-'} '
          '(${ApiClient.I.employeeCode ?? '-'})');

    if (_plans.isEmpty) {
      b.writeln('Hôm nay không có lịch làm việc.');
    } else {
      for (final p in _plans) {
        b.writeln('');
        b.writeln('Cửa hàng: ${p.shopName.isEmpty ? p.shopCode : p.shopName}'
            ' (${p.shopCode})');
        if ((p.shopAddress).trim().isNotEmpty) {
          b.writeln('Địa chỉ: ${p.shopAddress.trim()}');
        }
        final shift = p.shift;
        if (shift != null) {
          b.writeln('Ca: ${shift.code}'
              '${shift.timeText.isEmpty ? '' : ' • ${shift.timeText}'}');
        }
        final mine = _records.where((r) => r.shopId == p.shopId).toList()
          ..sort((a, b2) {
            final x = a.atdTime;
            final y = b2.atdTime;
            if (x == null || y == null) return 0;
            return x.compareTo(y);
          });
        final ins = mine.where((r) => r.isCheckIn).toList();
        final outs = mine.where((r) => !r.isCheckIn).toList();
        String t(AtdRecord? r) => r?.atdTime == null
            ? '--'
            : DateFormat('HH:mm:ss').format(r!.atdTime!);
        b.writeln('Chấm công vào: ${t(ins.isEmpty ? null : ins.first)}');
        b.writeln('Chấm công ra: ${t(outs.isEmpty ? null : outs.first)}');
        if (outs.length > 1) {
          b.writeln('Vào lần 2: '
              '${t(ins.length > 1 ? ins[1] : null)} • '
              'Ra lần 2: ${t(outs[1])}');
        }
        if ((p.note ?? '').trim().isNotEmpty) {
          b.writeln('Ghi chú: ${p.note!.trim()}');
        }
      }
    }
    b.writeln('');
    b.writeln('Tổng số lần chấm công: ${_records.length}/4');
    return b.toString().trim();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Báo cáo WhatsApp'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loading ? null : _load,
          ),
        ],
      ),
      body: _loading
          ? const LoadingView(message: 'Đang lập báo cáo...')
          : _error != null
              ? EmptyView(
                  message: 'Không lập được báo cáo.\n$_error',
                  icon: Icons.cloud_off_outlined,
                )
              : ListView(
                  padding: const EdgeInsets.all(12),
                  children: [
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: SelectableText(
                        _reportText(),
                        style: const TextStyle(
                          fontSize: 13,
                          height: 1.5,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: () async {
                          await Clipboard.setData(
                              ClipboardData(text: _reportText()));
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                  'Đã copy báo cáo — mở WhatsApp dán vào nhóm'),
                            ),
                          );
                        },
                        icon: const Icon(Icons.copy_all_outlined, size: 18),
                        label: const Text('Copy báo cáo để gửi WhatsApp'),
                      ),
                    ),
                  ],
                ),
    );
  }
}
