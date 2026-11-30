import 'dart:convert';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import 'api_client.dart';
import 'api_paths.dart';
import 'geo_mock.dart';

/// Tiện ích chuyển ngày <-> số int yyyyMMdd (server dùng int cho plan_date / atd_date).
int dateToInt(DateTime d) => d.year * 10000 + d.month * 100 + d.day;

DateTime intToDate(int v) => DateTime(v ~/ 10000, (v % 10000) ~/ 100, v % 100);

/// Server .NET trả "2026-11-27 08:00:00.0000000" -> DateTime.parse không đọc được.
DateTime? parseDotNetDate(String? s) {
  if (s == null || s.trim().isEmpty) return null;
  var t = s.trim().replaceFirst(' ', 'T');
  final m = RegExp(r'^(.*\.\d{6})\d+$').firstMatch(t);
  if (m != null) t = m.group(1)!;
  return DateTime.tryParse(t);
}

String globalUuid() {
  final rnd = Random.secure();
  final b = List<int>.generate(16, (_) => rnd.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  String hex(int v) => v.toRadixString(16).padLeft(2, '0');
  final h = b.map(hex).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-'
      '${h.substring(16, 20)}-${h.substring(20)}';
}

/// Một ca làm việc của cửa hàng (lấy từ shiftByShop / shift_list).
class ShiftItem {
  final int shiftId;
  final String code;
  final String? note;
  final DateTime? fromTime;
  final DateTime? toTime;

  ShiftItem({
    required this.shiftId,
    required this.code,
    this.note,
    this.fromTime,
    this.toTime,
  });

  bool get isOff => code.toUpperCase().contains('OFF');

  String get timeText {
    if (isOff) return 'Nghỉ';
    if (fromTime == null || toTime == null) return '';
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(fromTime!.hour)}:${two(fromTime!.minute)} - '
        '${two(toTime!.hour)}:${two(toTime!.minute)}';
  }
}

/// Một dòng lịch làm việc (đã được duyệt) của nhân viên.
class PlanItem {
  final int? id;

  /// UUID của dòng lịch đã duyệt — server dùng để gắn bản ghi chấm công.
  final String? uuid;
  final int shopId;
  final String shopCode;
  final String shopName;
  final String shopAddress;
  final int planDate;
  final int? shiftId;
  final List<ShiftItem> shifts;
  final bool locked;
  final String? previewImage;
  final double? latitude;
  final double? longitude;

  /// Mục đích / ghi chú của người đăng ký (server chỉ trả trong chi tiết request).
  String? note;

  PlanItem({
    this.id,
    this.uuid,
    required this.shopId,
    required this.shopCode,
    required this.shopName,
    required this.shopAddress,
    required this.planDate,
    this.shiftId,
    this.shifts = const [],
    this.locked = false,
    this.previewImage,
    this.latitude,
    this.longitude,
    this.note,
  });

  DateTime get date => intToDate(planDate);

  ShiftItem? get shift {
    if (shifts.isEmpty) return null;
    for (final s in shifts) {
      if (s.shiftId == shiftId) return s;
    }
    return shifts.first;
  }

  factory PlanItem.fromJson(Map<String, dynamic> j) {
    final rawShifts = j['shiftByShop'];
    final shifts = <ShiftItem>[];
    if (rawShifts is String && rawShifts.trim().startsWith('[')) {
      try {
        final list = jsonDecode(rawShifts);
        if (list is List) {
          for (final e in list) {
            if (e is Map) {
              shifts.add(ShiftItem(
                shiftId: _asInt(e['shift_id']) ?? 0,
                code: (e['shift_code'] ?? '').toString(),
                note: e['note']?.toString(),
                fromTime: parseDotNetDate(e['from_time']?.toString()),
                toTime: parseDotNetDate(e['to_time']?.toString()),
              ));
            }
          }
        }
      } catch (_) {}
    }
    final rawUuid = (j['UUID'] ?? j['uuid'] ?? j['Uuid'] ?? '').toString().trim();
    return PlanItem(
      id: _asInt(j['id']),
      uuid: rawUuid.isEmpty ? null : rawUuid,
      shopId: _asInt(j['shop_id']) ?? 0,
      shopCode: (j['shop_code'] ?? '').toString(),
      shopName: (j['shop_name'] ?? '').toString(),
      shopAddress: (j['shop_address'] ?? j['address'] ?? '').toString(),
      planDate: _asInt(j['plan_date']) ?? 0,
      shiftId: _asInt(j['shift_id']),
      shifts: shifts,
      locked: (_asInt(j['lock_change']) ?? 0) == 1,
      previewImage: j['image']?.toString(),
      latitude: _asDouble(j['latitude']),
      longitude: _asDouble(j['longitude']),
    );
  }
}

/// Cửa hàng nhân viên được phân công.
class StoreItem {
  final int shopId;
  final String shopCode;
  final String shopName;
  final String shopAddress;
  final String type;
  final List<int> shiftIds;

  StoreItem({
    required this.shopId,
    required this.shopCode,
    required this.shopName,
    required this.shopAddress,
    required this.type,
    this.shiftIds = const [],
  });

  factory StoreItem.fromJson(Map<String, dynamic> j) {
    final shiftIds = <int>[];
    final raw = (j['shiftByShop'] ?? '').toString();
    for (final part in raw.split(',')) {
      final v = int.tryParse(part.trim());
      if (v != null) shiftIds.add(v);
    }
    return StoreItem(
      shopId: _asInt(j['shop_id']) ?? 0,
      shopCode: (j['shop_code'] ?? '').toString(),
      shopName: (j['shop_name'] ?? '').toString(),
      shopAddress: (j['shop_address'] ?? j['address'] ?? '').toString(),
      type: (j['_type'] ?? j['shop_type_name'] ?? '').toString(),
      shiftIds: shiftIds,
    );
  }
}

/// Bộ quy trình đăng ký lịch (Prc_id + step_id + danh mục ca).
class RegisterConfig {
  final int prcId;
  final int stepId;
  final String processName;
  final List<ShiftItem> shifts;

  RegisterConfig({
    required this.prcId,
    required this.stepId,
    required this.processName,
    required this.shifts,
  });
}

int? _asInt(dynamic v) {
  if (v == null) return null;
  if (v is int) return v;
  if (v is double) return v.toInt();
  return int.tryParse(v.toString());
}

double? _asDouble(dynamic v) {
  if (v == null) return null;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString());
}

/// Kết quả đọc chi tiết các request đăng ký lịch: ghi chú/mục đích + ngày gần nhất.
class PlanMeta {
  final Map<String, String> notes;
  final int? latestPlanDate;

  PlanMeta({required this.notes, this.latestPlanDate});
}

/// Một lần chấm công (bản ghi đã lưu trên hệ thống).
class AtdRecord {
  final int id;
  final String uuid;
  final int shopId;
  final String shopCode;
  final String shopName;
  final String shopAddress;
  final int atdDate;
  final String atdType;
  final DateTime? atdTime;
  final String photo;
  final double? latitude;
  final double? longitude;
  final double? shopLat;
  final double? shopLng;
  final int? shiftId;
  final String shiftCode;
  final String distance;
  final String? requestNote;
  final String? requestName;
  final int? employeeRequest;
  final String? explanationUuid;

  AtdRecord({
    required this.id,
    required this.uuid,
    required this.shopId,
    required this.shopCode,
    required this.shopName,
    required this.shopAddress,
    required this.atdDate,
    required this.atdType,
    this.atdTime,
    required this.photo,
    this.latitude,
    this.longitude,
    this.shopLat,
    this.shopLng,
    this.shiftId,
    this.shiftCode = '',
    this.distance = '',
    this.requestNote,
    this.requestName,
    this.employeeRequest,
    this.explanationUuid,
  });

  bool get isCheckIn => atdType.toUpperCase() == 'CHECKIN';

  String get typeLabel => isCheckIn ? 'Chấm công vào' : 'Chấm công ra';

  factory AtdRecord.fromJson(Map<String, dynamic> j) {
    return AtdRecord(
      id: _asInt(j['id']) ?? 0,
      uuid: (j['UUID'] ?? j['uuid'] ?? '').toString(),
      shopId: _asInt(j['shop_id']) ?? 0,
      shopCode: (j['shop_code'] ?? '').toString(),
      shopName: (j['shop_name'] ?? '').toString(),
      shopAddress: (j['shop_address'] ?? '').toString(),
      atdDate: _asInt(j['atd_date']) ?? 0,
      atdType: (j['atd_type'] ?? '').toString().toUpperCase(),
      atdTime: parseDotNetDate(j['atd_time']?.toString()),
      photo: (j['atd_photo'] ?? '').toString(),
      latitude: _asDouble(j['latitude']),
      longitude: _asDouble(j['longitude']),
      shopLat: _asDouble(j['shop_lat']),
      shopLng: _asDouble(j['shop_long']),
      shiftId: _asInt(j['shift_id']),
      shiftCode: (j['shift_code'] ?? '').toString(),
      distance: (j['Distance'] ?? j['distance'] ?? '').toString(),
      requestNote: j['request_note']?.toString(),
      requestName: j['request_name']?.toString(),
      employeeRequest: _asInt(j['employee_request']),
      explanationUuid: (j['Explanation_transaction_uuid'] ?? '').toString(),
    );
  }
}

/// Một vi phạm cần giải trình (server trả trong `explanation`).
class ViolationItem {
  final int id;
  final int reportDate;
  final String requestNote;
  final int status;
  final String statusName;
  final String? transactionUuid;
  final int? employeeRequest;
  final String? requestName;
  final int? prcId;
  final String? shopName;
  final String? shopCode;
  final DateTime? requestTime;
  final String? note;

  ViolationItem({
    required this.id,
    required this.reportDate,
    required this.requestNote,
    required this.status,
    required this.statusName,
    this.transactionUuid,
    this.employeeRequest,
    this.requestName,
    this.prcId,
    this.shopName,
    this.shopCode,
    this.requestTime,
    this.note,
  });

  DateTime get date => intToDate(reportDate);

  bool get pending => status == 0;

  factory ViolationItem.fromJson(Map<String, dynamic> j) {
    return ViolationItem(
      id: _asInt(j['id']) ?? 0,
      reportDate: _asInt(j['report_date']) ?? 0,
      requestNote: (j['request_note'] ?? '').toString(),
      status: _asInt(j['explanation_plan_status']) ?? 0,
      statusName:
          (j['explanation_plan_status_name'] ?? 'Chưa giải trình').toString(),
      transactionUuid: j['transaction_uuid']?.toString(),
      employeeRequest: _asInt(j['employee_request']),
      requestName: j['request_name']?.toString(),
      prcId: _asInt(j['Prc_id']),
      shopName: j['shop_name']?.toString(),
      shopCode: j['shop_code']?.toString(),
      requestTime: parseDotNetDate(j['request_time']?.toString()),
      note: j['note']?.toString(),
    );
  }

  /// Dòng dữ liệu gửi kèm khi đăng ký giải trình.
  Map<String, dynamic> toRegisterRow(String note) => {
        'id': id,
        'report_date': reportDate,
        'request_note': requestNote,
        'transaction_uuid': transactionUuid ?? '',
        'employee_request': employeeRequest,
        'Prc_id': prcId,
        'note': note,
      };
}

/// Toàn bộ dữ liệu bảng công của 1 tháng.
class MonthAtd {
  final List<PlanItem> plans;
  final List<AtdRecord> records;
  final List<ViolationItem> violations;

  MonthAtd({
    required this.plans,
    required this.records,
    required this.violations,
  });

  List<PlanItem> plansOn(DateTime d) {
    final key = dateToInt(d);
    return plans.where((p) => p.planDate == key).toList();
  }

  List<AtdRecord> recordsOn(DateTime d) {
    final key = dateToInt(d);
    return records.where((r) => r.atdDate == key).toList();
  }

  List<ViolationItem> violationsOn(DateTime d) {
    final key = dateToInt(d);
    return violations.where((v) => v.reportDate == key).toList();
  }

  int get pendingViolations => violations.where((v) => v.pending).length;
}

/// Một yêu cầu (đơn từ) trong "Xem yêu cầu".
class RequestItem {
  final int requestId;
  final String typeProcess;
  final String processName;
  final String statusCode;
  final String status;
  final DateTime? createdDate;
  final String createdByName;
  final int step;
  final int totalStep;
  final int? createdBy;

  RequestItem({
    required this.requestId,
    required this.typeProcess,
    required this.processName,
    required this.statusCode,
    required this.status,
    this.createdDate,
    this.createdByName = '',
    this.step = 0,
    this.totalStep = 0,
    this.createdBy,
  });

  bool get approved => statusCode == 'ok';
  bool get rejected =>
      statusCode == 'reject' || status.toLowerCase().contains('từ chối');

  String get typeLabel {
    switch (typeProcess) {
      case 'add_plan':
        return 'Đăng ký lịch';
      case 'remove_plan':
        return 'Huỷ lịch';
      case 'add_result_plan':
        return 'Kết quả chấm công';
      case 'add_off':
        return 'Nghỉ phép';
      case 'ot_plan':
        return 'Làm thêm giờ';
      case 'change_plan':
        return 'Đổi lịch';
      case 'explanation_plan':
        return 'Giải trình vi phạm';
      default:
        return typeProcess.isEmpty ? 'Yêu cầu' : typeProcess;
    }
  }

  factory RequestItem.fromJson(Map<String, dynamic> j) {
    return RequestItem(
      requestId: _asInt(j['request_id']) ?? 0,
      typeProcess: (j['type_process'] ?? '').toString(),
      processName: (j['process_name'] ?? '').toString(),
      statusCode: (j['action_status_code'] ?? '').toString(),
      status: (j['action_status'] ?? '').toString(),
      createdDate: parseDotNetDate(j['created_date']?.toString()),
      createdByName: (j['created_by_name'] ?? '').toString(),
      step: _asInt(j['step']) ?? 0,
      totalStep: _asInt(j['total_step']) ?? 0,
      createdBy: _asInt(j['created_by']),
    );
  }
}

class AttendanceApi {
  AttendanceApi._();

  /// Lịch làm việc của 1 ngày. Server bắt buộc plan_date dạng int yyyyMMdd.
  static Future<ApiResponse> _plansRaw(DateTime date) {
    return ApiClient.I.post(
      ApiPaths.api_attendance_Mobiles_ewo_ATD_working_plan_GetList,
      data: {
        'employee_id': ApiClient.I.employeeId,
        'project_id': ApiClient.I.projectId,
        'employee_code': ApiClient.I.employeeCode ?? '',
        'login_name': ApiClient.I.loginName ?? '',
        'plan_date': dateToInt(date),
      },
    );
  }

  static Future<List<PlanItem>> plansForDate(DateTime date) async {
    final res = await _plansRaw(date);
    final out = <PlanItem>[];
    if (res.data is List) {
      for (final e in (res.data as List)) {
        if (e is Map) out.add(PlanItem.fromJson(Map<String, dynamic>.from(e)));
      }
    }
    return out;
  }

  /// Lấy lịch cả tuần: bắn song song 7 request (server chỉ hỗ trợ 1 ngày/lần).
  static Future<List<PlanItem>> plansForRange(DateTime from, DateTime to) async {
    final days = <DateTime>[];
    var d = DateTime(from.year, from.month, from.day);
    final end = DateTime(to.year, to.month, to.day);
    while (!d.isAfter(end)) {
      days.add(d);
      d = d.add(const Duration(days: 1));
    }
    final results = await Future.wait(days.map(plansForDate));
    final all = <PlanItem>[];
    for (final r in results) {
      all.addAll(r);
    }
    all.sort((a, b) {
      final c = a.planDate.compareTo(b.planDate);
      if (c != 0) return c;
      return a.shopName.compareTo(b.shopName);
    });
    return all;
  }

  /// Cửa hàng được phân công.
  static Future<ApiResponse> storesRaw() {
    return ApiClient.I.post(
      ApiPaths.api_attendance_Prcs_PrcGetStorePermission,
      data: {
        'project_id': ApiClient.I.projectId,
        'employee_id': ApiClient.I.employeeId,
      },
    );
  }

  static Future<List<StoreItem>> stores() async {
    final res = await storesRaw();
    final out = <StoreItem>[];
    final data = res.data;
    if (data is Map && data['store_list'] is List) {
      for (final e in (data['store_list'] as List)) {
        if (e is Map) out.add(StoreItem.fromJson(Map<String, dynamic>.from(e)));
      }
    }
    return out;
  }

  static final Map<int, ShopGeo> _shopGeoCache = {};

  /// Toạ độ cửa hàng: server không trả trong PrcGetStorePermission,
  /// nhưng mỗi dòng lịch làm việc đã duyệt đều có latitude/longitude của shop.
  /// Nên đọc từ lịch gần nhất (hôm nay, rồi lùi/tới vài ngày).
  static Future<ShopGeo?> shopCoordinates(int shopId) async {
    final cached = _shopGeoCache[shopId];
    if (cached != null) return cached;

    final today = DateTime.now();
    const offsets = [0, 1, -1, 2, -2, 3, -3, 7, -7];
    for (final o in offsets) {
      try {
        final list = await plansForDate(today.add(Duration(days: o)));
        for (final p in list) {
          if (p.shopId != shopId) continue;
          final lat = p.latitude;
          final lng = p.longitude;
          if (lat == null || lng == null) continue;
          final geo = ShopGeo(lat, lng);
          if (!geo.isValid) continue;
          _shopGeoCache[shopId] = geo;
          return geo;
        }
      } catch (_) {
        // bỏ qua ngày lỗi, thử ngày khác
      }
    }
    return null;
  }

  /// Cấu hình quy trình + danh mục ca (PrcGetprocess).
  static Future<ApiResponse> processRaw() {
    return ApiClient.I.post(
      ApiPaths.api_attendance_Prcs_PrcGetprocess,
      data: {'project_id': ApiClient.I.projectId},
    );
  }

  static Future<RegisterConfig?> registerConfig() async {
    final res = await processRaw();
    final data = res.data;
    if (data is! Map) return null;

    final shifts = <ShiftItem>[];
    if (data['shift_list'] is List) {
      for (final e in (data['shift_list'] as List)) {
        if (e is Map) {
          shifts.add(ShiftItem(
            shiftId: _asInt(e['shift_id']) ?? 0,
            code: (e['shift_code'] ?? '').toString(),
            note: e['note']?.toString(),
          ));
        }
      }
    }

    int? prcId;
    String name = '';
    if (data['process_list'] is List) {
      final list = (data['process_list'] as List)
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      // Ưu tiên quy trình "đăng ký lịch làm việc theo tuần", sau đó tới "Đăng kí lịch".
      for (final p in list) {
        final n = (p['process_name'] ?? '').toString().toLowerCase();
        if (n.contains('tuần') || n.contains('tuan')) {
          prcId = _asInt(p['Prc_id']);
          name = (p['process_name'] ?? '').toString();
          break;
        }
      }
      if (prcId == null) {
        for (final p in list) {
          final n = (p['process_name'] ?? '').toString().toLowerCase();
          if (n.contains('đăng k') || n.contains('dang k')) {
            prcId = _asInt(p['Prc_id']);
            name = (p['process_name'] ?? '').toString();
            break;
          }
        }
      }
    }
    if (prcId == null) return null;

    int? stepId;
    if (data['prc_process_by_step'] is List) {
      for (final e in (data['prc_process_by_step'] as List)) {
        if (e is! Map) continue;
        if (_asInt(e['Prc_id']) != prcId) continue;
        if ((_asInt(e['action_id']) ?? 0) == 1) {
          stepId = _asInt(e['step_id']);
          break;
        }
      }
    }
    if (stepId == null) return null;

    return RegisterConfig(
      prcId: prcId,
      stepId: stepId,
      processName: name,
      shifts: shifts,
    );
  }

  /// Đăng ký lịch làm việc (payload giống web: project_id/transaction_uuid/prc_id/step_id/action_id/note/data).
  static Future<ApiResponse> registerPlans({
    required int prcId,
    required int stepId,
    required List<Map<String, dynamic>> rows,
    String note = '',
  }) {
    return ApiClient.I.post(
      ApiPaths.api_attendance_Prcs_PrcRegisterWorkingplan,
      data: {
        'project_id': ApiClient.I.projectId,
        'transaction_uuid': globalUuid(),
        'prc_id': prcId,
        'step_id': stepId,
        'action_id': 1,
        'note': note,
        'data': rows,
      },
    );
  }

  static Map<String, dynamic> planRow({
    required int shopId,
    required DateTime date,
    required int shiftId,
  }) {
    final uuid = globalUuid();
    return {
      'transaction_uuid': uuid,
      'employee_id': ApiClient.I.employeeId,
      'shop_id': shopId,
      'plan_date': dateToInt(date),
      'shift_id': shiftId,
      'from_time': null,
      'to_time': null,
    };
  }

  /// Mục đích / ghi chú của lịch đã đăng ký: server chỉ trả trong chi tiết request,
  /// nên đọc các request "add_plan" gần nhất rồi dựng map "planDate|shopId" -> note.
  static Future<Map<String, String>> planNotes({int maxRequest = 6}) async {
    final meta = await planMeta(maxRequest: maxRequest);
    return meta.notes;
  }

  static Future<PlanMeta> planMeta({int maxRequest = 6}) async {
    final map = <String, String>{};
    int? latest;
    final res = await ApiClient.I.post(
      ApiPaths.api_attendance_Prcs_Prc_ProjectGetRequest,
      data: {
        'project_id': ApiClient.I.projectId,
        'employee_id': ApiClient.I.employeeId,
      },
    );
    final data = res.data;
    if (data is! Map || data['request_list'] is! List) {
      return PlanMeta(notes: map);
    }

    final ids = <int>[];
    for (final e in (data['request_list'] as List)) {
      if (e is! Map) continue;
      if ((e['type_process'] ?? '').toString() != 'add_plan') continue;
      final id = _asInt(e['request_id']);
      if (id != null) ids.add(id);
      if (ids.length >= maxRequest) break;
    }

    for (final id in ids) {
      final detail = await ApiClient.I.post(
        ApiPaths.api_attendance_Prcs_Prc_ProjectGetRequestDetail,
        data: {'project_id': ApiClient.I.projectId, 'request_id': id},
      );
      final d = detail.data;
      if (d is! Map || d['detail'] is! List) continue;
      for (final e in (d['detail'] as List)) {
        if (e is! Map) continue;
        final planDate = _asInt(e['plan_date']);
        if (planDate != null && (latest == null || planDate > latest)) {
          latest = planDate;
        }
        final note = (e['note'] ?? e['working_plan_note'] ?? '').toString().trim();
        if (note.isEmpty) continue;
        final key = '$planDate|${_asInt(e['shop_id'])}';
        map[key] = note;
      }
    }
    return PlanMeta(notes: map, latestPlanDate: latest);
  }

  static String? noteFor(PlanItem p, Map<String, String> notes) {
    return notes['${p.planDate}|${p.shopId}'];
  }

  /// Chấm công bằng ảnh: POST /api/attendance/Mobiles/attendance/upload/byshift
  /// body {model:{...}, data:[{uuid, shop_id, atd_date, atd_time, atd_type,
  /// atd_photo, latitude, longitude, accuracy, shift_id}]}
  ///
  /// `atd_photo` phải là **URL ảnh đã upload lên files.acacy.com.vn**
  /// (không phải base64) — giống bản Android.
  static Future<ApiResponse> uploadAttendance({
    required int shopId,
    required String photoUrl,
    required bool checkIn,
    double? latitude,
    double? longitude,
    double? accuracy,
    int? shiftId,
    String? planUuid,
    DateTime? at,
  }) async {
    final now = at ?? DateTime.now();
    final uuid = (planUuid != null && planUuid.trim().isNotEmpty)
        ? planUuid.trim()
        : globalUuid();
    final body = <String, dynamic>{
      'model': {
        'employee_id': ApiClient.I.employeeId,
        'project_id': ApiClient.I.projectId,
        'employee_code': ApiClient.I.employeeCode ?? '',
        'login_name': ApiClient.I.loginName ?? '',
        'device_id': ApiClient.I.deviceId ?? '',
      },
      'data': [
        {
          'uuid': uuid,
          'shop_id': shopId,
          'atd_date': dateToInt(now),
          'atd_time': now.toIso8601String(),
          'atd_type': checkIn ? 'CHECKIN' : 'CHECKOUT',
          'atd_photo': photoUrl,
          'latitude': latitude,
          'longitude': longitude,
          'accuracy': accuracy ?? 0,
          if (shiftId != null && shiftId > 0) 'shift_id': shiftId,
        }
      ],
    };
    return ApiClient.I.post(
      ApiPaths.api_attendance_Mobiles_attendance_upload_byshift,
      data: body,
    );
  }

  /// Kiểm tra sau khi gửi: server này luôn trả "OK" kể cả khi không ghi được,
  /// nên phải đọc lại bảng công để biết bản ghi đã thật sự vào hệ thống chưa.
  static Future<AtdRecord?> findRecord({
    required DateTime at,
    required bool checkIn,
    Duration window = const Duration(minutes: 5),
  }) async {
    final records = await recordsForDate(at);
    final type = checkIn ? 'CHECKIN' : 'CHECKOUT';
    AtdRecord? best;
    for (final r in records) {
      if (r.atdType.toUpperCase() != type) continue;
      final t = r.atdTime;
      if (t == null) continue;
      final diff = t.difference(at).inSeconds.abs();
      if (diff <= window.inSeconds) {
        if (best == null || diff < best.atdTime!.difference(at).inSeconds.abs()) {
          best = r;
        }
      }
    }
    return best;
  }

  /// Kiểm tra rule chấm công (server trả cảnh báo nếu có).
  static Future<ApiResponse> checkRule() {
    return ApiClient.I.post(
      ApiPaths.api_attendance_Mobiles_Mobile_Check_Rule_CO,
      data: ApiClient.I.stdBody(),
    );
  }

  /// Toàn bộ bảng công 1 tháng: lịch, các lần chấm công (kèm ảnh) và vi phạm.
  static Future<MonthAtd> monthData(DateTime month) async {
    final from = DateTime(month.year, month.month, 1);
    final to = DateTime(month.year, month.month + 1, 0);
    final res = await ApiClient.I.post(
      ApiPaths.api_attendance_Prcs_Prc_ATD_Result,
      data: {
        'employee_id': ApiClient.I.employeeId,
        'project_id': ApiClient.I.projectId,
        'from_date': dateToInt(from),
        'to_date': dateToInt(to),
      },
    );
    final plans = <PlanItem>[];
    final records = <AtdRecord>[];
    final violations = <ViolationItem>[];
    final data = res.data;
    if (data is Map) {
      final rawPlan = data['plan'];
      if (rawPlan is List) {
        for (final e in rawPlan) {
          if (e is Map) plans.add(PlanItem.fromJson(Map<String, dynamic>.from(e)));
        }
      }
      final rawResult = data['result'];
      if (rawResult is List) {
        for (final e in rawResult) {
          if (e is Map) records.add(AtdRecord.fromJson(Map<String, dynamic>.from(e)));
        }
      }
      final rawExplanation = data['explanation'];
      if (rawExplanation is List) {
        for (final e in rawExplanation) {
          if (e is Map) {
            violations.add(ViolationItem.fromJson(Map<String, dynamic>.from(e)));
          }
        }
      }
    }
    records.sort((a, b) {
      final x = a.atdTime;
      final y = b.atdTime;
      if (x == null || y == null) return 0;
      return x.compareTo(y);
    });
    return MonthAtd(plans: plans, records: records, violations: violations);
  }

  /// Các lần chấm công của đúng 1 ngày (dùng để kiểm tra sau khi gửi).
  static Future<List<AtdRecord>> recordsForDate(DateTime date) async {
    final res = await ApiClient.I.post(
      ApiPaths.api_attendance_Prcs_Prc_ATD_Result,
      data: {
        'employee_id': ApiClient.I.employeeId,
        'project_id': ApiClient.I.projectId,
        'from_date': dateToInt(date),
        'to_date': dateToInt(date),
      },
    );
    final out = <AtdRecord>[];
    final data = res.data;
    if (data is Map && data['result'] is List) {
      for (final e in (data['result'] as List)) {
        if (e is Map) out.add(AtdRecord.fromJson(Map<String, dynamic>.from(e)));
      }
    }
    return out;
  }

  /// Danh sách yêu cầu/đơn từ của nhân viên.
  static Future<List<RequestItem>> requests() async {
    final res = await ApiClient.I.post(
      ApiPaths.api_attendance_Prcs_Prc_ProjectGetRequest,
      data: {
        'project_id': ApiClient.I.projectId,
        'employee_id': ApiClient.I.employeeId,
      },
    );
    final out = <RequestItem>[];
    final data = res.data;
    if (data is Map && data['request_list'] is List) {
      for (final e in (data['request_list'] as List)) {
        if (e is Map) out.add(RequestItem.fromJson(Map<String, dynamic>.from(e)));
      }
    }
    out.sort((a, b) {
      final x = a.createdDate;
      final y = b.createdDate;
      if (x == null || y == null) return 0;
      return y.compareTo(x);
    });
    return out;
  }

  /// Chi tiết 1 yêu cầu: các bước duyệt + dòng chi tiết.
  static Future<Map<String, dynamic>> requestDetail(int requestId) async {
    final res = await ApiClient.I.post(
      ApiPaths.api_attendance_Prcs_Prc_ProjectGetRequestDetail,
      data: {
        'project_id': ApiClient.I.projectId,
        'request_id': requestId,
      },
    );
    final data = res.data;
    if (data is Map) return Map<String, dynamic>.from(data);
    return const {};
  }

  /// Gửi giải trình cho 1 vi phạm.
  ///
  /// `files` là danh sách ảnh đã upload lên files.acacy.com.vn
  /// (cùng định dạng {FILE_NAME, file_url} mà hệ thống dùng).
  static Future<ApiResponse> registerExplanation({
    required List<ViolationItem> violations,
    required String note,
    List<Map<String, dynamic>> files = const [],
  }) async {
    return ApiClient.I.post(
      ApiPaths.api_attendance_Prcs_PrcRegisterExplanation,
      data: {
        'model': {
          'employee_id': ApiClient.I.employeeId,
          'project_id': ApiClient.I.projectId,
          'employee_code': ApiClient.I.employeeCode ?? '',
          'login_name': ApiClient.I.loginName ?? '',
          'device_id': ApiClient.I.deviceId ?? '',
        },
        'data': violations.map((v) => v.toRegisterRow(note)).toList(),
        'files': files,
      },
    );
  }

  static void logError(String where, Object e) {
    if (kDebugMode) debugPrint('$where: $e');
  }
}

/// Cho phép truyền lỗi mạng ra UI gọn hơn.
String shortError(Object e) {
  if (e is DioException) return e.message ?? 'network error';
  return e.toString();
}
