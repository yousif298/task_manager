import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';

void main() => runApp(const OpsFlowApp());

const _uuid = Uuid();
const _blue = Color(0xFF2563EB);
const _purple = Color(0xFF7C3AED);
const _green = Color(0xFF10B981);
const _orange = Color(0xFFF59E0B);
const _red = Color(0xFFEF4444);
const _ink = Color(0xFF0F172A);
const _muted = Color(0xFF64748B);
const _bg = Color(0xFFF6F8FC);
const _line = Color(0xFFE2E8F0);

class OpsFlowApp extends StatelessWidget {
  const OpsFlowApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'OpsFlow AI Local',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: _bg,
        colorScheme: ColorScheme.fromSeed(seedColor: _blue),
        appBarTheme: const AppBarTheme(
          centerTitle: false,
          elevation: 0,
          backgroundColor: _bg,
          foregroundColor: _ink,
        ),
        cardTheme: CardThemeData(
          elevation: 0,
          color: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
            side: const BorderSide(color: _line),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: _line),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: _line),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: _blue, width: 1.5),
          ),
        ),
      ),
      home: const Shell(),
    );
  }
}

enum RequestStatus { newRequest, needsVisit, planning, converted, closed }

enum VisitStatus {
  scheduled,
  onTheWay,
  checkedIn,
  reportSubmitted,
  completed,
  cancelled,
}

enum TaskStatus { backlog, assigned, inProgress, waiting, review, done }

enum Priority { low, medium, high, urgent }

String enumLabel(Object v) {
  final s = v.toString().split('.').last;
  return s
      .replaceAllMapped(RegExp(r'([A-Z])'), (m) => ' ${m[1]}')
      .trim()
      .split(' ')
      .map((w) => '${w[0].toUpperCase()}${w.substring(1)}')
      .join(' ');
}

Color priorityColor(Priority p) => switch (p) {
  Priority.low => _green,
  Priority.medium => _orange,
  Priority.high => _red,
  Priority.urgent => _purple,
};

class Employee {
  final String id, name, role, team, phone;

  const Employee({
    required this.id,
    required this.name,
    required this.role,
    required this.team,
    required this.phone,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'role': role,
    'team': team,
    'phone': phone,
  };

  factory Employee.fromJson(Map<String, dynamic> j) => Employee(
    id: j['id'],
    name: j['name'],
    role: j['role'],
    team: j['team'],
    phone: j['phone'],
  );
}

class Client {
  final String id, name, company, phone, address;

  const Client({
    required this.id,
    required this.name,
    required this.company,
    required this.phone,
    required this.address,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'company': company,
    'phone': phone,
    'address': address,
  };

  factory Client.fromJson(Map<String, dynamic> j) => Client(
    id: j['id'],
    name: j['name'],
    company: j['company'],
    phone: j['phone'],
    address: j['address'],
  );
}

class WhiteboardCard {
  final String id, title, body, type;
  final DateTime createdAt;
  final bool approved;

  const WhiteboardCard({
    required this.id,
    required this.title,
    required this.body,
    required this.type,
    required this.createdAt,
    this.approved = false,
  });

  WhiteboardCard copyWith({bool? approved}) => WhiteboardCard(
    id: id,
    title: title,
    body: body,
    type: type,
    createdAt: createdAt,
    approved: approved ?? this.approved,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'body': body,
    'type': type,
    'createdAt': createdAt.toIso8601String(),
    'approved': approved,
  };

  factory WhiteboardCard.fromJson(Map<String, dynamic> j) => WhiteboardCard(
    id: j['id'],
    title: j['title'],
    body: j['body'],
    type: j['type'],
    createdAt: DateTime.parse(j['createdAt']),
    approved: j['approved'] == true,
  );
}

class OpsRequest {
  final String id, title, description, category, clientId;
  final String? assignedEmployeeId;
  final Priority priority;
  final RequestStatus status;
  final bool needVisit;
  final DateTime createdAt;
  final String aiPlan;
  final List<WhiteboardCard> board;
  final List<String> assignedEmployeeIds;

  const OpsRequest({
    required this.id,
    required this.title,
    required this.description,
    required this.category,
    required this.clientId,
    required this.priority,
    required this.status,
    required this.needVisit,
    required this.createdAt,
    this.assignedEmployeeId,
    this.aiPlan = '',
    this.board = const [],
    this.assignedEmployeeIds = const [],
  });

  List<String> get allAssignedEmployeeIds => assignedEmployeeIds.isNotEmpty
      ? assignedEmployeeIds
      : [if (assignedEmployeeId != null) assignedEmployeeId!];

  OpsRequest copyWith({
    RequestStatus? status,
    String? assignedEmployeeId,
    String? aiPlan,
    List<WhiteboardCard>? board,
    List<String>? assignedEmployeeIds,
  }) => OpsRequest(
    id: id,
    title: title,
    description: description,
    category: category,
    clientId: clientId,
    priority: priority,
    status: status ?? this.status,
    needVisit: needVisit,
    createdAt: createdAt,
    assignedEmployeeId: assignedEmployeeIds != null
        ? assignedEmployeeIds.firstOrNull
        : assignedEmployeeId ?? this.assignedEmployeeId,
    aiPlan: aiPlan ?? this.aiPlan,
    board: board ?? this.board,
    assignedEmployeeIds: assignedEmployeeIds ?? this.assignedEmployeeIds,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'description': description,
    'category': category,
    'clientId': clientId,
    'assignedEmployeeId': assignedEmployeeId,
    'assignedEmployeeIds': assignedEmployeeIds,
    'priority': priority.index,
    'status': status.index,
    'needVisit': needVisit,
    'createdAt': createdAt.toIso8601String(),
    'aiPlan': aiPlan,
    'board': board.map((e) => e.toJson()).toList(),
  };

  factory OpsRequest.fromJson(Map<String, dynamic> j) => OpsRequest(
    id: j['id'],
    title: j['title'],
    description: j['description'],
    category: j['category'],
    clientId: j['clientId'],
    assignedEmployeeId: j['assignedEmployeeId'],
    assignedEmployeeIds: List<String>.from(
      j['assignedEmployeeIds'] ??
          (j['assignedEmployeeId'] == null ? [] : [j['assignedEmployeeId']]),
    ),
    priority: Priority.values[j['priority']],
    status: RequestStatus.values[j['status']],
    needVisit: j['needVisit'],
    createdAt: DateTime.parse(j['createdAt']),
    aiPlan: j['aiPlan'] ?? '',
    board: (j['board'] as List? ?? [])
        .map((e) => WhiteboardCard.fromJson(e))
        .toList(),
  );
}

enum EvidenceType { image, video, audio, file }

EvidenceType evidenceTypeForFileName(String fileName) {
  final extension = fileName.split('.').last.toLowerCase();
  if (['jpg', 'jpeg', 'png', 'gif', 'webp'].contains(extension)) {
    return EvidenceType.image;
  }
  if (['mp4', 'mov', 'webm', 'avi'].contains(extension)) {
    return EvidenceType.video;
  }
  if (['mp3', 'wav', 'm4a', 'aac', 'ogg'].contains(extension)) {
    return EvidenceType.audio;
  }
  return EvidenceType.file;
}

class DefectEvidence {
  final String id, fileName;
  final EvidenceType type;
  final int size;

  const DefectEvidence({
    required this.id,
    required this.fileName,
    required this.type,
    required this.size,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'fileName': fileName,
    'type': type.index,
    'size': size,
  };

  factory DefectEvidence.fromJson(Map<String, dynamic> j) => DefectEvidence(
    id: j['id'],
    fileName: j['fileName'],
    type: EvidenceType.values[j['type'] ?? EvidenceType.file.index],
    size: j['size'] ?? 0,
  );
}

class InspectionDefect {
  final String id, title, description, severity, voiceTranscript;
  final List<DefectEvidence> evidence;
  final DateTime createdAt;

  const InspectionDefect({
    required this.id,
    required this.title,
    required this.description,
    required this.severity,
    this.voiceTranscript = '',
    this.evidence = const [],
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'description': description,
    'severity': severity,
    'voiceTranscript': voiceTranscript,
    'evidence': evidence.map((item) => item.toJson()).toList(),
    'createdAt': createdAt.toIso8601String(),
  };

  factory InspectionDefect.fromJson(Map<String, dynamic> j) => InspectionDefect(
    id: j['id'],
    title: j['title'],
    description: j['description'] ?? '',
    severity: j['severity'] ?? 'Medium',
    voiceTranscript: j['voiceTranscript'] ?? '',
    evidence: (j['evidence'] as List? ?? [])
        .map((item) => DefectEvidence.fromJson(item))
        .toList(),
    createdAt: DateTime.parse(j['createdAt']),
  );
}

class Visit {
  final String id,
      title,
      requestId,
      clientId,
      location,
      description,
      mapsUrl,
      report,
      proposal;
  final String? assignedEmployeeId;
  final VisitStatus status;
  final DateTime scheduledAt;
  final bool reportApproved;
  final List<InspectionDefect> defects;

  const Visit({
    required this.id,
    required this.title,
    required this.requestId,
    required this.clientId,
    required this.location,
    required this.scheduledAt,
    required this.status,
    this.description = '',
    this.mapsUrl = '',
    this.assignedEmployeeId,
    this.report = '',
    this.proposal = '',
    this.reportApproved = false,
    this.defects = const [],
  });

  Visit copyWith({
    VisitStatus? status,
    String? report,
    String? assignedEmployeeId,
    bool? reportApproved,
    String? proposal,
    List<InspectionDefect>? defects,
    String? description,
    String? mapsUrl,
  }) => Visit(
    id: id,
    title: title,
    requestId: requestId,
    clientId: clientId,
    location: location,
    scheduledAt: scheduledAt,
    status: status ?? this.status,
    assignedEmployeeId: assignedEmployeeId ?? this.assignedEmployeeId,
    report: report ?? this.report,
    proposal: proposal ?? this.proposal,
    reportApproved: reportApproved ?? this.reportApproved,
    defects: defects ?? this.defects,
    description: description ?? this.description,
    mapsUrl: mapsUrl ?? this.mapsUrl,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'requestId': requestId,
    'clientId': clientId,
    'location': location,
    'scheduledAt': scheduledAt.toIso8601String(),
    'status': status.index,
    'assignedEmployeeId': assignedEmployeeId,
    'report': report,
    'reportApproved': reportApproved,
    'proposal': proposal,
    'defects': defects.map((item) => item.toJson()).toList(),
    'description': description,
    'mapsUrl': mapsUrl,
  };

  factory Visit.fromJson(Map<String, dynamic> j) => Visit(
    id: j['id'],
    title: j['title'],
    requestId: j['requestId'],
    clientId: j['clientId'],
    location: j['location'],
    scheduledAt: DateTime.parse(j['scheduledAt']),
    status: VisitStatus.values[j['status']],
    assignedEmployeeId: j['assignedEmployeeId'],
    report: j['report'] ?? '',
    reportApproved: j['reportApproved'] == true,
    proposal: j['proposal'] ?? '',
    defects: (j['defects'] as List? ?? [])
        .map((item) => InspectionDefect.fromJson(item))
        .toList(),
    description: j['description'] ?? '',
    mapsUrl: j['mapsUrl'] ?? '',
  );
}

enum ProjectStatus { planning, inProgress, completed, cancelled }

class Project {
  final String id, title, requestId, visitId, clientId, proposal;
  final ProjectStatus status;
  final DateTime createdAt;

  const Project({
    required this.id,
    required this.title,
    required this.requestId,
    required this.visitId,
    required this.clientId,
    required this.proposal,
    required this.status,
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'requestId': requestId,
    'visitId': visitId,
    'clientId': clientId,
    'proposal': proposal,
    'status': status.index,
    'createdAt': createdAt.toIso8601String(),
  };

  factory Project.fromJson(Map<String, dynamic> j) => Project(
    id: j['id'],
    title: j['title'],
    requestId: j['requestId'] ?? '',
    visitId: j['visitId'] ?? '',
    clientId: j['clientId'],
    proposal: j['proposal'] ?? '',
    status: ProjectStatus.values[j['status'] ?? 0],
    createdAt: DateTime.parse(j['createdAt']),
  );
}

class PurchaseInvoice {
  final String id, projectId, vendor, description, status;
  final double amount;
  final DateTime createdAt;

  const PurchaseInvoice({
    required this.id,
    required this.projectId,
    required this.vendor,
    required this.description,
    required this.status,
    required this.amount,
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'projectId': projectId,
    'vendor': vendor,
    'description': description,
    'status': status,
    'amount': amount,
    'createdAt': createdAt.toIso8601String(),
  };

  factory PurchaseInvoice.fromJson(Map<String, dynamic> j) => PurchaseInvoice(
    id: j['id'],
    projectId: j['projectId'],
    vendor: j['vendor'],
    description: j['description'] ?? '',
    status: j['status'] ?? 'Draft',
    amount: (j['amount'] as num).toDouble(),
    createdAt: DateTime.parse(j['createdAt']),
  );
}

class TaskDraft {
  final String id, requestId, title, description, notes;
  final String? assignedEmployeeId;
  final Priority priority;
  final DateTime? dueDate;
  final bool needsVisit, needsApproval, needsMaterials;
  final int order;
  final List<DefectEvidence> attachments;

  const TaskDraft({
    required this.id,
    required this.requestId,
    required this.title,
    required this.description,
    this.assignedEmployeeId,
    required this.priority,
    this.dueDate,
    this.needsVisit = false,
    this.needsApproval = false,
    this.needsMaterials = false,
    this.notes = '',
    required this.order,
    this.attachments = const [],
  });

  TaskDraft copyWith({int? order}) => TaskDraft(
    id: id,
    requestId: requestId,
    title: title,
    description: description,
    assignedEmployeeId: assignedEmployeeId,
    priority: priority,
    dueDate: dueDate,
    needsVisit: needsVisit,
    needsApproval: needsApproval,
    needsMaterials: needsMaterials,
    notes: notes,
    order: order ?? this.order,
    attachments: attachments,
  );
}

class WorkTask {
  final String id, title, description, clientId, requestId, visitId, projectId;
  final String? assignedEmployeeId;
  final Priority priority;
  final TaskStatus status;
  final DateTime? dueAt;
  final List<String> checklist;
  final bool needsVisit, needsApproval, needsMaterials;
  final String notes;
  final int order;
  final List<DefectEvidence> attachments;

  const WorkTask({
    required this.id,
    required this.title,
    required this.description,
    required this.clientId,
    this.requestId = '',
    this.visitId = '',
    this.projectId = '',
    this.assignedEmployeeId,
    required this.priority,
    required this.status,
    required this.dueAt,
    required this.checklist,
    this.needsVisit = false,
    this.needsApproval = false,
    this.needsMaterials = false,
    this.notes = '',
    this.order = 0,
    this.attachments = const [],
  });

  WorkTask copyWith({
    TaskStatus? status,
    String? projectId,
    String? assignedEmployeeId,
    bool clearAssignee = false,
  }) => WorkTask(
    id: id,
    title: title,
    description: description,
    clientId: clientId,
    requestId: requestId,
    visitId: visitId,
    projectId: projectId ?? this.projectId,
    assignedEmployeeId: clearAssignee
        ? null
        : assignedEmployeeId ?? this.assignedEmployeeId,
    priority: priority,
    status: status ?? this.status,
    dueAt: dueAt,
    checklist: checklist,
    needsVisit: needsVisit,
    needsApproval: needsApproval,
    needsMaterials: needsMaterials,
    notes: notes,
    order: order,
    attachments: attachments,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'description': description,
    'clientId': clientId,
    'requestId': requestId,
    'visitId': visitId,
    'projectId': projectId,
    'assignedEmployeeId': assignedEmployeeId,
    'priority': priority.index,
    'status': status.index,
    'dueAt': dueAt?.toIso8601String(),
    'checklist': checklist,
    'needsVisit': needsVisit,
    'needsApproval': needsApproval,
    'needsMaterials': needsMaterials,
    'notes': notes,
    'order': order,
    'attachments': attachments.map((item) => item.toJson()).toList(),
  };

  factory WorkTask.fromJson(Map<String, dynamic> j) => WorkTask(
    id: j['id'],
    title: j['title'],
    description: j['description'],
    clientId: j['clientId'],
    requestId: j['requestId'] ?? '',
    visitId: j['visitId'] ?? '',
    projectId: j['projectId'] ?? '',
    assignedEmployeeId: j['assignedEmployeeId'],
    priority: Priority.values[j['priority']],
    status: TaskStatus.values[j['status']],
    dueAt: j['dueAt'] == null ? null : DateTime.parse(j['dueAt']),
    checklist: List<String>.from(j['checklist'] ?? []),
    needsVisit: j['needsVisit'] == true,
    needsApproval: j['needsApproval'] == true,
    needsMaterials: j['needsMaterials'] == true,
    notes: j['notes'] ?? '',
    order: j['order'] ?? 0,
    attachments: (j['attachments'] as List? ?? [])
        .map((item) => DefectEvidence.fromJson(item))
        .toList(),
  );
}

class AiPlannerService {
  static const _endpoint = 'https://openrouter.ai/api/v1/chat/completions';

  static Future<String> generatePlan({
    required String apiKey,
    required OpsRequest request,
    required Client client,
    Employee? employee,
    required List<WhiteboardCard> approvedNotes,
    required List<Visit> visits,
    required List<WorkTask> tasks,
    required String existingPlan,
  }) async {
    final approvedContext = approvedNotes.isEmpty
        ? '- لا توجد ملاحظات Whiteboard معتمدة.'
        : approvedNotes
              .asMap()
              .entries
              .map(
                (entry) =>
                    '[WB-${entry.key + 1}] النوع: ${entry.value.type}\nالعنوان: ${entry.value.title}\nالنص الأصلي: ${entry.value.body}',
              )
              .join('\n\n');
    final approvedVisits = visits.where((v) => v.reportApproved).toList();
    final visitContext = approvedVisits.isEmpty
        ? '- No approved visit forms/reports.'
        : approvedVisits
              .map(
                (v) =>
                    '- ${v.title} (${enumLabel(v.status)}): ${v.report.isEmpty ? 'No submitted report' : v.report}',
              )
              .join('\n');
    final taskContext = tasks.isEmpty
        ? '- No linked tasks.'
        : tasks.map((t) => '- ${t.title}: ${enumLabel(t.status)}').join('\n');
    final prompt =
        '''
You are an operations planning assistant inside a generic task/visit management app.
Create a practical, dynamic plan for this request. This may be a re-plan.
Return Arabic output only. Do not reveal hidden chain-of-thought. Use structured operational planning.
Treat request/client/assignment records and visit/task status as trusted system data.
For whiteboard and meeting notes, use ONLY the approved notes listed below. Never infer or use unapproved notes.
Do not invent project requirements. Every requirement must be supported by the supplied data.
When a requirement cannot be determined, write "غير محدد - يحتاج تأكيد" and add the exact confirmation question.
The approved Whiteboard is a primary source, not optional background context.
You MUST include every supplied [WB-x] item exactly once in the Whiteboard section and reference its [WB-x] id again in every requirement, decision, risk, or task derived from it.
Do not copy unclear wording blindly: rewrite it professionally while preserving its exact meaning.
Never merge two Whiteboard items if doing so would hide either source. Never omit an item.
Use short headings, numbered items, and bullet points. Avoid long paragraphs and generic advice.

Request:
- Title: ${request.title}
- Description: ${request.description}
- Category: ${request.category}
- Priority: ${enumLabel(request.priority)}
- Needs visit: ${request.needVisit}
- Client: ${client.name} / ${client.company}
- Assigned employee: ${employee == null ? 'Not assigned yet' : '${employee.name} - ${employee.role}'}

Approved whiteboard and meeting notes:
$approvedContext

Linked visits and submitted forms/reports:
$visitContext

Current linked tasks:
$taskContext

Previous plan (revise it when present):
${existingPlan.isEmpty ? 'No previous plan.' : existingPlan}

Use the previous plan only to identify changes. Rebuild the response using the required format instead of copying the old structure.

Format:
1) ملخص تنفيذي
   - الهدف في سطرين كحد أقصى
   - النتيجة النهائية المطلوبة
   - حالة الخطة: جديدة أو إعادة تخطيط وسبب التغيير
2) Whiteboard المعتمدة بعد تحسين الصياغة
   أنشئ بندًا مستقلًا لكل [WB-x] بنفس الترتيب، واستخدم هذا القالب حرفيًا:
   - المرجع: [WB-x]
   - العنوان الأصلي: عنوان البطاقة
   - الصياغة الاحترافية: إعادة كتابة واضحة وكاملة لنفس المعلومة
   - التصنيف: قرار / متطلب / مخاطرة / سؤال / ملاحظة اجتماع / فكرة
   - تأثيرها على الخطة: المرحلة أو المتطلب أو التاسك الذي تتسبب فيه
   - الإجراء المطلوب: إجراء محدد أو "لا يوجد إجراء مباشر"
   بعد القائمة اكتب: "تمت معالجة X من X ملاحظات Whiteboard المعتمدة".
3) فهم الطلب والمصادر المستخدمة
   - اذكر Request وVisit وTasks وWhiteboard المستخدمة فعليًا
   - لا تذكر مصدرًا لم يتم استخدامه
4) متطلبات المشروع
   - نطاق العمل: نقاط محددة لما سيتم تنفيذه وما هو خارج النطاق
   - المتطلبات الفنية: مواصفات، مقاسات، جودة، أنظمة أو معايير مطلوبة
   - الخامات والمعدات: اسم كل خامة أو معدة، الكمية إن كانت معروفة، وحالة التوفير
   - الموارد البشرية: التخصص أو الدور المطلوب لكل جزء، بدون افتراض أسماء موظفين
   - الموقع والزيارات: الموقع، نوع الزيارة، المعاينات والقياسات المطلوبة
   - الموافقات: كل موافقة مطلوبة، صاحب الموافقة، والمرحلة التي تمنعها
   - المخرجات والتسليمات: مستندات، صور، تقارير، أعمال أو ملفات يجب تسليمها
   - الوقت والميزانية: المواعيد والتكلفة إن كانت مذكورة فقط
   - الاعتماديات والقيود: ما يجب أن يحدث أولًا وأي قيود تؤثر على التنفيذ
   - متطلبات غير محددة: اكتب لكل عنصر "غير محدد - يحتاج تأكيد" مع سؤال مباشر
   استخدم نقاط checklist قصيرة وواضحة، وضع أمام كل نقطة الحالة: [مؤكد] أو [يحتاج تأكيد].
   أضف مرجع [WB-x] بجوار كل متطلب مأخوذ من Whiteboard.
5) الأسئلة أو البيانات الناقصة، مرتبة حسب تأثيرها على التنفيذ
6) Pipeline ديناميكي
   لكل مرحلة: الاسم، المدخلات، الخطوات، المخرجات، المسؤول المقترح، شرط الانتقال، والحالة
7) Tasks مقترحة
   لكل Task: العنوان، الوصف، المسؤول/التخصص، الأولوية، الاعتماديات، Definition of Done، ومراجع [WB-x]
8) لو محتاج Visit: فورم المعاينة المقترح
9) المخاطر والاعتمادات مع مراجع [WB-x] عند وجودها
10) Definition of Done للمشروع ونقطة الموافقة التالية

Final validation before answering:
- Confirm internally that every [WB-x] appears in section 2.
- Confirm that the processed count equals ${approvedNotes.length} of ${approvedNotes.length}.
- If there are no approved Whiteboard notes, explicitly say so and do not use unapproved notes.
''';
    try {
      final res = await http
          .post(
            Uri.parse(_endpoint),
            headers: {
              'Authorization': 'Bearer ${apiKey.trim()}',
              'Content-Type': 'application/json',
              'HTTP-Referer': 'https://local.opsflow.prototype',
              'X-OpenRouter-Title': 'OpsFlow Local AI Prototype',
            },
            body: jsonEncode({
              'model': 'openai/gpt-4o-mini',
              'messages': [
                {
                  'role': 'system',
                  'content':
                      'You create highly structured, source-traceable operational plans. Approved Whiteboard items must remain visible, be professionally rewritten without changing meaning, and be linked to the requirements and tasks they produce.',
                },
                {'role': 'user', 'content': prompt},
              ],
            }),
          )
          .timeout(const Duration(seconds: 45));

      Map<String, dynamic>? data;
      try {
        data = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      } on FormatException {
        // The status-specific message below is more useful than a JSON error.
      }

      if (res.statusCode < 200 || res.statusCode >= 300) {
        final providerMessage = data?['error']?['message']?.toString();
        final message = switch (res.statusCode) {
          401 => 'The OpenRouter API key is invalid or expired.',
          402 => 'The OpenRouter account has insufficient credits.',
          429 => 'OpenRouter rate limit reached. Try again shortly.',
          _ =>
            providerMessage ?? 'OpenRouter request failed (${res.statusCode}).',
        };
        throw Exception(message);
      }

      final content = data?['choices']?[0]?['message']?['content']?.toString();
      if (content == null || content.trim().isEmpty) {
        throw Exception('OpenRouter returned an empty AI response.');
      }
      return content.trim();
    } on http.ClientException {
      throw Exception(
        'Could not connect to OpenRouter. Check your internet connection.',
      );
    } on TimeoutException {
      throw Exception('OpenRouter took too long to respond. Try again.');
    } on FormatException {
      throw Exception('OpenRouter returned an unreadable response.');
    }
  }

  static Future<String> assistTaskWriting({
    required String apiKey,
    required OpsRequest request,
    required String fieldName,
    required String currentText,
  }) async {
    final prompt =
        '''
أنت مساعد كتابة احترافي لإدارة العمليات.
اكتب باللغة العربية فقط.
المطلوب هو ${currentText.trim().isEmpty ? 'اقتراح' : 'تحسين وإعادة ترتيب'} حقل $fieldName لطلب أو تاسك داخل نظام إدارة العمليات:

عنوان الطلب: ${request.title}
وصف الطلب: ${request.description}
التصنيف: ${request.category}
الأولوية: ${enumLabel(request.priority)}
النص الحالي: ${currentText.trim().isEmpty ? 'لا يوجد نص بعد' : currentText}

أعد النص النهائي فقط بدون مقدمة أو شرح. اجعله واضحًا، عمليًا، ومختصرًا، ولا تضف معلومات غير موجودة أو مؤكدة.
''';
    try {
      final response = await http
          .post(
            Uri.parse(_endpoint),
            headers: {
              'Authorization': 'Bearer ${apiKey.trim()}',
              'Content-Type': 'application/json',
              'HTTP-Referer': 'https://local.opsflow.prototype',
              'X-OpenRouter-Title': 'OpsFlow Local AI Prototype',
            },
            body: jsonEncode({
              'model': 'openai/gpt-4o-mini',
              'messages': [
                {
                  'role': 'system',
                  'content':
                      'You improve operational request and task titles, descriptions, and notes without inventing facts.',
                },
                {'role': 'user', 'content': prompt},
              ],
            }),
          )
          .timeout(const Duration(seconds: 45));
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final message = data['error']?['message']?.toString();
        throw Exception(
          message ?? 'OpenRouter request failed (${response.statusCode}).',
        );
      }
      final content = data['choices']?[0]?['message']?['content']?.toString();
      if (content == null || content.trim().isEmpty) {
        throw Exception('AI returned an empty suggestion.');
      }
      return content.trim();
    } on http.ClientException {
      throw Exception('Could not connect to OpenRouter.');
    } on TimeoutException {
      throw Exception('OpenRouter took too long to respond.');
    } on FormatException {
      throw Exception('OpenRouter returned an unreadable response.');
    }
  }
}

class Store extends ChangeNotifier {
  List<Client> clients = [];
  List<Employee> employees = [];
  List<OpsRequest> requests = [];
  List<Visit> visits = [];
  List<WorkTask> tasks = [];
  List<Project> projects = [];
  List<PurchaseInvoice> purchaseInvoices = [];
  String openRouterKey = '';
  bool loaded = false;
  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    if (!p.containsKey('ops_ai_data_v1')) {
      _seed();
      await save();
    } else {
      final d = jsonDecode(p.getString('ops_ai_data_v1')!);
      clients = (d['clients'] as List).map((e) => Client.fromJson(e)).toList();
      employees = (d['employees'] as List)
          .map((e) => Employee.fromJson(e))
          .toList();
      requests = (d['requests'] as List)
          .map((e) => OpsRequest.fromJson(e))
          .toList();
      visits = (d['visits'] as List).map((e) => Visit.fromJson(e)).toList();
      tasks = (d['tasks'] as List).map((e) => WorkTask.fromJson(e)).toList();
      projects = (d['projects'] as List? ?? [])
          .map((e) => Project.fromJson(e))
          .toList();
      purchaseInvoices = (d['purchaseInvoices'] as List? ?? [])
          .map((e) => PurchaseInvoice.fromJson(e))
          .toList();
      openRouterKey = (d['openRouterKey'] as String? ?? '').trim();
      // Clear the non-OpenRouter placeholder shipped by an older prototype.
      if (!openRouterKey.startsWith('sk-or-v1-')) openRouterKey = '';
    }
    loaded = true;
    notifyListeners();
  }

  Future<void> save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString(
      'ops_ai_data_v1',
      jsonEncode({
        'clients': clients.map((e) => e.toJson()).toList(),
        'employees': employees.map((e) => e.toJson()).toList(),
        'requests': requests.map((e) => e.toJson()).toList(),
        'visits': visits.map((e) => e.toJson()).toList(),
        'tasks': tasks.map((e) => e.toJson()).toList(),
        'projects': projects.map((e) => e.toJson()).toList(),
        'purchaseInvoices': purchaseInvoices.map((e) => e.toJson()).toList(),
        'openRouterKey': openRouterKey,
      }),
    );
  }

  Client client(String id) =>
      clients.firstWhere((c) => c.id == id, orElse: () => clients.first);

  Employee? employee(String? id) => id == null || id.isEmpty
      ? null
      : employees.where((e) => e.id == id).cast<Employee?>().firstOrNull;

  void setApiKey(String key) {
    openRouterKey = key.trim();
    save();
    notifyListeners();
  }

  void addRequest(OpsRequest r) {
    requests.insert(0, r);
    save();
    notifyListeners();
  }

  void updateRequest(OpsRequest r) {
    requests = requests.map((x) => x.id == r.id ? r : x).toList();
    save();
    notifyListeners();
  }

  void createVisitFromRequest(OpsRequest r) {
    addVisitFromRequest(
      r,
      Visit(
        id: _uuid.v4(),
        title: 'Inspection: ${r.title}',
        requestId: r.id,
        clientId: r.clientId,
        assignedEmployeeId: r.assignedEmployeeId,
        location: client(r.clientId).address,
        scheduledAt: DateTime.now().add(const Duration(days: 1)),
        status: VisitStatus.scheduled,
      ),
    );
  }

  void addVisitFromRequest(OpsRequest request, Visit visit) {
    visits.insert(0, visit);
    updateRequest(request.copyWith(status: RequestStatus.needsVisit));
  }

  void submitReport(Visit v, String report) {
    visits = visits
        .map(
          (x) => x.id == v.id
              ? x.copyWith(
                  status: VisitStatus.reportSubmitted,
                  report: report,
                  reportApproved: false,
                )
              : x,
        )
        .toList();
    final r = requests.firstWhere((x) => x.id == v.requestId);
    updateRequest(r.copyWith(status: RequestStatus.planning));
  }

  void taskFromVisit(Visit v) {
    tasks.insert(
      0,
      WorkTask(
        id: _uuid.v4(),
        title: 'Execute work: ${v.title.replaceFirst('Inspection: ', '')}',
        description: v.report.isEmpty
            ? 'Generated from visit report.'
            : v.report,
        clientId: v.clientId,
        requestId: v.requestId,
        visitId: v.id,
        assignedEmployeeId: v.assignedEmployeeId,
        priority: Priority.high,
        status: TaskStatus.assigned,
        dueAt: DateTime.now().add(const Duration(days: 3)),
        checklist: const [
          'Review report',
          'Confirm scope',
          'Execute work',
          'Upload proof',
          'Request approval',
        ],
      ),
    );
    visits = visits
        .map(
          (x) => x.id == v.id
              ? x.copyWith(status: VisitStatus.completed, reportApproved: true)
              : x,
        )
        .toList();
    final r = requests.firstWhere((x) => x.id == v.requestId);
    updateRequest(r.copyWith(status: RequestStatus.converted));
  }

  void taskFromRequest(OpsRequest r) {
    tasks.insert(
      0,
      WorkTask(
        id: _uuid.v4(),
        title: r.title,
        description: r.description,
        clientId: r.clientId,
        requestId: r.id,
        assignedEmployeeId: r.assignedEmployeeId,
        priority: r.priority,
        status: r.assignedEmployeeId == null
            ? TaskStatus.backlog
            : TaskStatus.assigned,
        dueAt: DateTime.now().add(const Duration(days: 2)),
        checklist: const [
          'Confirm requirement',
          'Plan execution',
          'Start task',
          'Add proof',
          'Close task',
        ],
      ),
    );
    updateRequest(r.copyWith(status: RequestStatus.converted));
  }

  int createTasksFromDrafts(OpsRequest request, List<TaskDraft> drafts) {
    final validDrafts =
        drafts.where((draft) => draft.title.trim().isNotEmpty).toList()
          ..sort((a, b) => a.order.compareTo(b.order));
    for (final draft in validDrafts.reversed) {
      tasks.insert(
        0,
        WorkTask(
          id: _uuid.v4(),
          title: draft.title.trim(),
          description: draft.description.trim(),
          clientId: request.clientId,
          requestId: request.id,
          assignedEmployeeId: draft.assignedEmployeeId,
          priority: draft.priority,
          status: draft.assignedEmployeeId == null
              ? TaskStatus.backlog
              : TaskStatus.assigned,
          dueAt: draft.dueDate,
          checklist: const [],
          needsVisit: draft.needsVisit,
          needsApproval: draft.needsApproval,
          needsMaterials: draft.needsMaterials,
          notes: draft.notes.trim(),
          order: draft.order,
          attachments: draft.attachments,
        ),
      );
    }
    if (validDrafts.isNotEmpty) {
      updateRequest(request.copyWith(status: RequestStatus.converted));
    }
    return validDrafts.length;
  }

  void moveTask(WorkTask t, TaskStatus s) {
    tasks = tasks.map((x) => x.id == t.id ? x.copyWith(status: s) : x).toList();
    save();
    notifyListeners();
  }

  void assignTask(WorkTask task, String? employeeId) {
    tasks = tasks
        .map(
          (item) => item.id == task.id
              ? item.copyWith(
                  assignedEmployeeId: employeeId,
                  clearAssignee: employeeId == null,
                  status:
                      employeeId == null && item.status == TaskStatus.assigned
                      ? TaskStatus.backlog
                      : item.status,
                )
              : item,
        )
        .toList();
    save();
    notifyListeners();
  }

  void setVisitReportApproval(Visit visit, bool approved) {
    visits = visits
        .map(
          (item) => item.id == visit.id
              ? item.copyWith(reportApproved: approved)
              : item,
        )
        .toList();
    save();
    notifyListeners();
  }

  void saveInspectionDefect(Visit visit, InspectionDefect defect) {
    final exists = visit.defects.any((item) => item.id == defect.id);
    final defects = exists
        ? visit.defects
              .map((item) => item.id == defect.id ? defect : item)
              .toList()
        : [...visit.defects, defect];
    visits = visits
        .map(
          (item) => item.id == visit.id
              ? item.copyWith(defects: defects, reportApproved: false)
              : item,
        )
        .toList();
    save();
    notifyListeners();
  }

  void deleteInspectionDefect(Visit visit, InspectionDefect defect) {
    visits = visits
        .map(
          (item) => item.id == visit.id
              ? item.copyWith(
                  defects: item.defects
                      .where((value) => value.id != defect.id)
                      .toList(),
                  reportApproved: false,
                )
              : item,
        )
        .toList();
    save();
    notifyListeners();
  }

  void addBoardCard(OpsRequest r, WhiteboardCard card) {
    updateRequest(
      r.copyWith(board: [card, ...r.board], status: RequestStatus.planning),
    );
  }

  void setBoardCardApproval(OpsRequest r, WhiteboardCard card, bool approved) {
    updateRequest(
      r.copyWith(
        board: r.board
            .map(
              (item) =>
                  item.id == card.id ? item.copyWith(approved: approved) : item,
            )
            .toList(),
      ),
    );
  }

  void updateBoardCard(OpsRequest r, WhiteboardCard card) {
    updateRequest(
      r.copyWith(
        board: r.board.map((item) => item.id == card.id ? card : item).toList(),
      ),
    );
  }

  void deleteBoardCard(OpsRequest r, WhiteboardCard card) {
    updateRequest(
      r.copyWith(board: r.board.where((item) => item.id != card.id).toList()),
    );
  }

  Future<void> generateAiPlan(OpsRequest r) async {
    if (!openRouterKey.startsWith('sk-or-v1-')) {
      throw Exception('Add OpenRouter API key from More > AI Settings first.');
    }
    final plan = await AiPlannerService.generatePlan(
      apiKey: openRouterKey,
      request: r,
      client: client(r.clientId),
      employee: employee(r.assignedEmployeeId),
      approvedNotes: r.board.where((note) => note.approved).toList(),
      visits: visits.where((visit) => visit.requestId == r.id).toList(),
      tasks: tasks.where((task) => task.requestId == r.id).toList(),
      existingPlan: r.aiPlan,
    );
    updateRequest(r.copyWith(aiPlan: plan, status: RequestStatus.planning));
  }

  Future<String> assistTaskWriting(
    OpsRequest request, {
    required String fieldName,
    required String currentText,
  }) {
    if (!openRouterKey.startsWith('sk-or-v1-')) {
      throw Exception('Add OpenRouter API key from More > AI Settings first.');
    }
    return AiPlannerService.assistTaskWriting(
      apiKey: openRouterKey,
      request: request,
      fieldName: fieldName,
      currentText: currentText,
    );
  }

  Future<void> generateVisitProposal(Visit visit) async {
    if (!openRouterKey.startsWith('sk-or-v1-')) {
      throw Exception('Add OpenRouter API key from More > AI Settings first.');
    }
    if (!visit.reportApproved ||
        (visit.report.trim().isEmpty && visit.defects.isEmpty)) {
      throw Exception('Approve the inspection report before using AI.');
    }
    final request = requests.firstWhere((item) => item.id == visit.requestId);
    final defectSummary = visit.defects.isEmpty
        ? 'No defects recorded.'
        : visit.defects
              .map(
                (defect) =>
                    '[${defect.severity}] ${defect.title}: ${defect.description}. Voice transcript: ${defect.voiceTranscript}. Evidence: ${defect.evidence.map((item) => item.fileName).join(', ')}',
              )
              .join('\n');
    final aiVisit = visit.copyWith(
      report: '${visit.report}\n\nRecorded defects:\n$defectSummary',
    );
    final proposal = await AiPlannerService.generatePlan(
      apiKey: openRouterKey,
      request: request,
      client: client(visit.clientId),
      employee: employee(visit.assignedEmployeeId),
      approvedNotes: request.board.where((note) => note.approved).toList(),
      visits: [aiVisit],
      tasks: tasks.where((task) => task.requestId == request.id).toList(),
      existingPlan: visit.proposal,
    );
    visits = visits
        .map(
          (item) =>
              item.id == visit.id ? item.copyWith(proposal: proposal) : item,
        )
        .toList();
    await save();
    notifyListeners();
  }

  Project convertVisitToProject(Visit visit) {
    final existing = projects
        .where((item) => item.visitId == visit.id)
        .firstOrNull;
    if (existing != null) return existing;
    final project = Project(
      id: _uuid.v4(),
      title: visit.title.replaceFirst('Inspection: ', ''),
      requestId: visit.requestId,
      visitId: visit.id,
      clientId: visit.clientId,
      proposal: visit.proposal,
      status: ProjectStatus.planning,
      createdAt: DateTime.now(),
    );
    projects.insert(0, project);
    final related = tasks
        .where(
          (task) =>
              task.requestId == visit.requestId || task.visitId == visit.id,
        )
        .toList();
    if (related.isEmpty) {
      tasks.addAll([
        WorkTask(
          id: _uuid.v4(),
          title: 'Review inspection and proposal',
          description: visit.report,
          clientId: visit.clientId,
          requestId: visit.requestId,
          visitId: visit.id,
          projectId: project.id,
          priority: Priority.high,
          status: TaskStatus.backlog,
          dueAt: null,
          checklist: const [],
          needsApproval: true,
          order: 0,
        ),
        WorkTask(
          id: _uuid.v4(),
          title: 'Prepare materials and execution',
          description: 'Prepare project materials and execution requirements.',
          clientId: visit.clientId,
          requestId: visit.requestId,
          visitId: visit.id,
          projectId: project.id,
          priority: Priority.medium,
          status: TaskStatus.backlog,
          dueAt: null,
          checklist: const [],
          needsMaterials: true,
          order: 1,
        ),
      ]);
    } else {
      tasks = tasks
          .map(
            (task) => related.any((item) => item.id == task.id)
                ? task.copyWith(projectId: project.id)
                : task,
          )
          .toList();
    }
    final request = requests
        .where((item) => item.id == visit.requestId)
        .firstOrNull;
    if (request != null) {
      requests = requests
          .map(
            (item) => item.id == request.id
                ? item.copyWith(status: RequestStatus.converted)
                : item,
          )
          .toList();
    }
    save();
    notifyListeners();
    return project;
  }

  void addPurchaseInvoice(PurchaseInvoice invoice) {
    purchaseInvoices.insert(0, invoice);
    save();
    notifyListeners();
  }

  void addProjectTask(WorkTask task) {
    tasks.add(task);
    save();
    notifyListeners();
  }

  Future<void> resetDemo() async {
    _seed();
    await save();
    notifyListeners();
  }

  void _seed() {
    clients = const [
      Client(
        id: 'c1',
        name: 'Ahmed Nabil',
        company: 'Nabil Properties',
        phone: '+20 100 111 2222',
        address: 'New Cairo, Lotus',
      ),
      Client(
        id: 'c2',
        name: 'Mona Adel',
        company: 'North Clinic',
        phone: '+20 111 333 5555',
        address: 'Nasr City',
      ),
      Client(
        id: 'c3',
        name: 'Omar Samir',
        company: 'Prime Retail',
        phone: '+20 122 444 7777',
        address: 'Sheikh Zayed',
      ),
    ];
    employees = const [
      Employee(
        id: 'e1',
        name: 'Mohamed Field',
        role: 'Field Engineer',
        team: 'Operations',
        phone: '+20 100 000 1111',
      ),
      Employee(
        id: 'e2',
        name: 'Sara Sales',
        role: 'Sales Consultant',
        team: 'Sales',
        phone: '+20 100 000 2222',
      ),
      Employee(
        id: 'e3',
        name: 'Hassan Tech',
        role: 'Technician',
        team: 'Maintenance',
        phone: '+20 100 000 3333',
      ),
      Employee(
        id: 'e4',
        name: 'Nour PM',
        role: 'Project Manager',
        team: 'Projects',
        phone: '+20 100 000 4444',
      ),
      Employee(
        id: 'e5',
        name: 'Mohamed 5',
        role: 'Field Engineer',
        team: 'Operations',
        phone: '+20 100 000 1111',
      ),
      Employee(
        id: 'e6',
        name: 'Mohamed 6',
        role: 'Field Engineer',
        team: 'Operations',
        phone: '+20 100 000 1111',
      ),
      Employee(
        id: 'e7',
        name: 'Mohamed 7',
        role: 'Field Engineer',
        team: 'Operations',
        phone: '+20 100 000 1111',
      ),
      Employee(
        id: 'e8',
        name: 'Mohamed 8',
        role: 'Field Engineer',
        team: 'Operations',
        phone: '+20 100 000 1111',
      ),
    ];
    requests = [
      OpsRequest(
        id: 'r1',
        title: 'Apartment renovation inspection',
        description:
            'Client needs inspection, damage photos, estimate, and material list.',
        category: 'Construction',
        clientId: 'c1',
        assignedEmployeeId: 'e1',
        priority: Priority.high,
        status: RequestStatus.needsVisit,
        needVisit: true,
        createdAt: DateTime.now().subtract(const Duration(hours: 5)),
        board: [
          WhiteboardCard(
            id: 'b1',
            title: 'Scope idea',
            body:
                'Visit should produce photos, BOQ items, risks, and expected execution tasks.',
            type: 'Idea',
            createdAt: DateTime.now().subtract(const Duration(hours: 3)),
          ),
        ],
      ),
      OpsRequest(
        id: 'r2',
        title: 'Quarterly safety audit',
        description: 'Checklist visit for branch safety compliance.',
        category: 'Audit',
        clientId: 'c3',
        priority: Priority.medium,
        status: RequestStatus.newRequest,
        needVisit: true,
        createdAt: DateTime.now().subtract(const Duration(days: 1)),
      ),
      OpsRequest(
        id: 'r3',
        title: 'Prepare support proposal',
        description: 'Create proposal for monthly maintenance package.',
        category: 'Sales',
        clientId: 'c2',
        assignedEmployeeId: 'e2',
        priority: Priority.low,
        status: RequestStatus.newRequest,
        needVisit: false,
        createdAt: DateTime.now().subtract(const Duration(days: 2)),
      ),
    ];
    visits = [
      Visit(
        id: 'v1',
        title: 'Inspection: Apartment renovation inspection',
        requestId: 'r1',
        clientId: 'c1',
        assignedEmployeeId: 'e1',
        location: 'New Cairo, Lotus',
        scheduledAt: DateTime.now().add(const Duration(hours: 3)),
        status: VisitStatus.scheduled,
      ),
    ];
    tasks = [
      WorkTask(
        id: 't1',
        title: 'Draft quotation template',
        description: 'Build reusable quote items and tax/discount structure.',
        clientId: 'c1',
        requestId: 'r1',
        assignedEmployeeId: 'e4',
        priority: Priority.medium,
        status: TaskStatus.inProgress,
        dueAt: DateTime.now().add(const Duration(days: 1)),
        checklist: const ['Add line items', 'Add discount', 'Review PDF'],
      ),
    ];
    projects = [];
    purchaseInvoices = [];
    openRouterKey = '';
  }
}

extension FirstOrNull<E> on Iterable<E> {
  E? get firstOrNull => isEmpty ? null : first;
}

class StoreProvider extends InheritedNotifier<Store> {
  const StoreProvider({super.key, required Store store, required super.child})
    : super(notifier: store);

  static Store of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<StoreProvider>()!.notifier!;
}

class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  final store = Store();
  int tab = 0;

  @override
  void initState() {
    super.initState();
    store.load();
  }

  @override
  Widget build(BuildContext context) {
    return StoreProvider(
      store: store,
      child: AnimatedBuilder(
        animation: store,
        builder: (_, __) {
          if (!store.loaded)
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          final pages = [
            const DashboardPage(),
            const RequestsPage(),
            const VisitsPage(),
            const ProjectsPage(),
            const TasksPage(),
            const MorePage(),
          ];
          return Scaffold(
            body: SafeArea(child: pages[tab]),
            bottomNavigationBar: NavigationBar(
              selectedIndex: tab,
              onDestinationSelected: (i) => setState(() => tab = i),
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.space_dashboard_outlined),
                  selectedIcon: Icon(Icons.space_dashboard),
                  label: 'Home',
                ),
                NavigationDestination(
                  icon: Icon(Icons.inbox_outlined),
                  selectedIcon: Icon(Icons.inbox),
                  label: 'Requests',
                ),
                NavigationDestination(
                  icon: Icon(Icons.route_outlined),
                  selectedIcon: Icon(Icons.route),
                  label: 'Visits',
                ),
                NavigationDestination(
                  icon: Icon(Icons.apartment_outlined),
                  selectedIcon: Icon(Icons.apartment),
                  label: 'Projects',
                ),
                NavigationDestination(
                  icon: Icon(Icons.view_kanban_outlined),
                  selectedIcon: Icon(Icons.view_kanban),
                  label: 'Tasks',
                ),
                NavigationDestination(
                  icon: Icon(Icons.more_horiz),
                  label: 'More',
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class PageShell extends StatelessWidget {
  final String title, subtitle;
  final Widget child;
  final List<Widget> actions;

  const PageShell({
    super.key,
    required this.title,
    required this.subtitle,
    required this.child,
    this.actions = const [],
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(18, 12, 18, 0),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w900,
                      color: _ink,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(subtitle, style: const TextStyle(color: _muted)),
                ],
              ),
            ),
            ...actions,
          ],
        ),
        const SizedBox(height: 18),
        Expanded(child: child),
      ],
    ),
  );
}

class DashboardPage extends StatelessWidget {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = StoreProvider.of(context);
    return PageShell(
      title: 'OpsFlow AI',
      subtitle: 'Requests, visits, tasks, AI planning and whiteboard',
      actions: [
        FilledButton.icon(
          onPressed: () => showRequestSheet(context),
          icon: const Icon(Icons.add),
          label: const Text('New'),
        ),
      ],
      child: ListView(
        children: [
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [_blue, _purple]),
              borderRadius: BorderRadius.circular(28),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'AI planning workspace',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                SizedBox(height: 8),
                Text(
                  'Create a request, optionally assign an employee, generate structured planning, then convert to visit or task.',
                  style: TextStyle(color: Colors.white70, height: 1.4),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          GridView.count(
            crossAxisCount: MediaQuery.sizeOf(context).width > 700 ? 4 : 2,
            childAspectRatio: 1.55,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            physics: const NeverScrollableScrollPhysics(),
            shrinkWrap: true,
            children: [
              KpiCard(
                'Open Requests',
                '${s.requests.where((e) => e.status != RequestStatus.closed).length}',
                Icons.inbox,
                _blue,
              ),
              KpiCard(
                'Employees',
                '${s.employees.length}',
                Icons.groups,
                _green,
              ),
              KpiCard(
                'AI Plans',
                '${s.requests.where((e) => e.aiPlan.isNotEmpty).length}',
                Icons.auto_awesome,
                _purple,
              ),
              KpiCard(
                'Board Notes',
                '${s.requests.fold<int>(0, (v, e) => v + e.board.length)}',
                Icons.dashboard_customize,
                _orange,
              ),
            ],
          ),
          const SizedBox(height: 16),
          const SectionTitle('Latest requests'),
          ...s.requests.take(4).map((r) => RequestCard(r: r)),
        ],
      ),
    );
  }
}

class KpiCard extends StatelessWidget {
  final String title, value;
  final IconData icon;
  final Color color;

  const KpiCard(this.title, this.value, this.icon, this.color, {super.key});

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: CircleAvatar(
              backgroundColor: color.withOpacity(.12),
              child: Icon(icon, color: color),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w900,
                color: _ink,
              ),
            ),
          ),
          Expanded(
            child: Text(title, style: const TextStyle(color: _muted)),
          ),
        ],
      ),
    ),
  );
}

class SectionTitle extends StatelessWidget {
  final String text;

  const SectionTitle(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10, top: 6),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w900,
        color: _ink,
      ),
    ),
  );
}

class ExpandableText extends StatefulWidget {
  final String text;
  final int collapsedLines;

  const ExpandableText(this.text, {super.key, this.collapsedLines = 2});

  @override
  State<ExpandableText> createState() => _ExpandableTextState();
}

class _ExpandableTextState extends State<ExpandableText> {
  bool expanded = false;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        widget.text,
        maxLines: expanded ? null : widget.collapsedLines,
        overflow: expanded ? TextOverflow.visible : TextOverflow.ellipsis,
        style: const TextStyle(color: _muted, height: 1.35),
      ),
      if (widget.text.length > 90)
        TextButton(
          style: TextButton.styleFrom(
            padding: EdgeInsets.zero,
            visualDensity: VisualDensity.compact,
          ),
          onPressed: () => setState(() => expanded = !expanded),
          child: Text(expanded ? 'Show less' : 'Show more'),
        ),
    ],
  );
}

class RequestsPage extends StatelessWidget {
  const RequestsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = StoreProvider.of(context);
    return PageShell(
      title: 'Requests',
      subtitle: 'Optional assignee + AI planning + whiteboard',
      actions: [
        FilledButton.icon(
          onPressed: () => showRequestSheet(context),
          icon: const Icon(Icons.add),
          label: const Text('Create'),
        ),
      ],
      child: ListView(
        children: s.requests.map((r) => RequestCard(r: r)).toList(),
      ),
    );
  }
}

class RequestCard extends StatelessWidget {
  final OpsRequest r;

  const RequestCard({super.key, required this.r});

  @override
  Widget build(BuildContext context) {
    final s = StoreProvider.of(context);
    final c = s.client(r.clientId);
    final assignedEmployees = r.allAssignedEmployeeIds
        .map(s.employee)
        .whereType<Employee>()
        .toList();
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => StoreProvider(
              store: s,
              child: RequestDetailsPage(requestId: r.id),
            ),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      r.title,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                        color: _ink,
                      ),
                    ),
                  ),
                  Chip(
                    label: Text(enumLabel(r.status)),
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                r.description,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: _muted, height: 1.35),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  MiniPill(Icons.business, c.company),
                  MiniPill(Icons.category, r.category),
                  MiniPill(
                    Icons.people,
                    assignedEmployees.isEmpty
                        ? 'Unassigned'
                        : assignedEmployees.map((item) => item.name).join(', '),
                  ),
                  MiniPill(
                    Icons.flag,
                    enumLabel(r.priority),
                    color: priorityColor(r.priority),
                  ),
                  if (r.aiPlan.isNotEmpty)
                    const MiniPill(Icons.auto_awesome, 'AI Plan'),
                  if (r.board.isNotEmpty)
                    MiniPill(
                      Icons.dashboard_customize,
                      '${r.board.length} notes',
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  OutlinedButton.icon(
                    onPressed: () => s.createVisitFromRequest(r),
                    icon: const Icon(Icons.route),
                    label: const Text('Visit'),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: () => s.taskFromRequest(r),
                    icon: const Icon(Icons.task_alt),
                    label: const Text('Task'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class MiniPill extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color? color;

  const MiniPill(this.icon, this.text, {this.color, super.key});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
    decoration: BoxDecoration(
      color: (color ?? _blue).withOpacity(.09),
      borderRadius: BorderRadius.circular(999),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: color ?? _blue),
        const SizedBox(width: 6),
        Text(
          text,
          style: TextStyle(
            color: color ?? _ink,
            fontWeight: FontWeight.w700,
            fontSize: 12,
          ),
        ),
      ],
    ),
  );
}

class RequestDetailsPage extends StatefulWidget {
  final String requestId;

  const RequestDetailsPage({super.key, required this.requestId});

  @override
  State<RequestDetailsPage> createState() => _RequestDetailsPageState();
}

class _RequestDetailsPageState extends State<RequestDetailsPage> {
  bool loadingAi = false;

  @override
  Widget build(BuildContext context) {
    final s = StoreProvider.of(context);
    final r = s.requests.firstWhere((e) => e.id == widget.requestId);
    final c = s.client(r.clientId);
    final assignedEmployees = r.allAssignedEmployeeIds
        .map(s.employee)
        .whereType<Employee>()
        .toList();
    final approvedNotes = r.board.where((note) => note.approved).length;
    final linkedVisits = s.visits.where((visit) => visit.requestId == r.id);
    final linkedTasks = s.tasks.where((task) => task.requestId == r.id).toList()
      ..sort((a, b) => a.order.compareTo(b.order));
    return Scaffold(
      appBar: AppBar(title: const Text('Request workspace')),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    r.title,
                    style: const TextStyle(
                      fontSize: 25,
                      fontWeight: FontWeight.w900,
                      color: _ink,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    r.description,
                    style: const TextStyle(color: _muted, height: 1.45),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      MiniPill(Icons.business, c.company),
                      MiniPill(
                        Icons.people,
                        assignedEmployees.isEmpty
                            ? 'No employees assigned'
                            : assignedEmployees
                                  .map((item) => item.name)
                                  .join(', '),
                      ),
                      MiniPill(
                        Icons.priority_high,
                        enumLabel(r.priority),
                        color: priorityColor(r.priority),
                      ),
                      MiniPill(
                        Icons.route,
                        r.needVisit ? 'Needs visit' : 'No visit needed',
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SectionTitle('Assignment'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Assign one or more employees',
                    style: TextStyle(fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: s.employees.map((employee) {
                      final selected = r.allAssignedEmployeeIds.contains(
                        employee.id,
                      );
                      return FilterChip(
                        selected: selected,
                        avatar: const Icon(Icons.person, size: 18),
                        label: Text(employee.name),
                        onSelected: (value) {
                          final ids = [...r.allAssignedEmployeeIds];
                          if (value) {
                            if (!ids.contains(employee.id))
                              ids.add(employee.id);
                          } else {
                            ids.remove(employee.id);
                          }
                          s.updateRequest(r.copyWith(assignedEmployeeIds: ids));
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    assignedEmployees.isEmpty
                        ? 'No employees selected.'
                        : '${assignedEmployees.length} employees selected.',
                    style: const TextStyle(color: _muted),
                  ),
                ],
              ),
            ),
          ),

          const SectionTitle('AI Planning'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      MiniPill(Icons.inventory_2, 'System data'),
                      MiniPill(
                        Icons.verified,
                        '$approvedNotes approved notes',
                        color: approvedNotes > 0 ? _green : _muted,
                      ),
                      MiniPill(
                        Icons.route,
                        '${linkedVisits.where((v) => v.reportApproved).length}/${linkedVisits.length} approved reports',
                      ),
                      MiniPill(Icons.task_alt, '${linkedTasks.length} tasks'),
                      MiniPill(
                        r.aiPlan.isEmpty ? Icons.edit_note : Icons.refresh,
                        r.aiPlan.isEmpty
                            ? 'Draft pipeline'
                            : 'Re-plan pipeline',
                        color: _purple,
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          s.openRouterKey.isEmpty
                              ? 'Add your API key from More > AI Settings first.'
                              : 'Uses system data and approved notes only. Re-plan whenever approved data changes.',
                          style: const TextStyle(color: _muted),
                        ),
                      ),
                      FilledButton.icon(
                        onPressed: loadingAi
                            ? null
                            : () async {
                                setState(() => loadingAi = true);
                                try {
                                  await s.generateAiPlan(r);
                                  if (context.mounted)
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text('AI plan generated'),
                                      ),
                                    );
                                } catch (err) {
                                  if (context.mounted)
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text(err.toString())),
                                    );
                                } finally {
                                  if (mounted)
                                    setState(() => loadingAi = false);
                                }
                              },
                        icon: loadingAi
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.auto_awesome),
                        label: Text(r.aiPlan.isEmpty ? 'Plan' : 'Re-plan'),
                      ),
                    ],
                  ),
                  if (r.aiPlan.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    ExpansionTile(
                      initiallyExpanded: false,
                      tilePadding: EdgeInsets.zero,
                      childrenPadding: const EdgeInsets.only(bottom: 12),
                      leading: const Icon(Icons.auto_awesome, color: _purple),
                      title: const Text(
                        'AI Generated Plan',
                        style: TextStyle(fontWeight: FontWeight.w900),
                      ),
                      subtitle: const Text(
                        'Tap to view or hide the complete plan',
                      ),
                      children: [
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: _bg,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: _line),
                          ),
                          child: SelectableText(
                            r.aiPlan,
                            style: const TextStyle(height: 1.5, color: _ink),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SectionTitle('Whiteboard / meeting notes'),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => showBoardSheet(context, r),
                  icon: const Icon(Icons.add),
                  label: const Text('Add card'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () {
                    final plan = r.aiPlan.isEmpty ? 'No AI plan yet' : r.aiPlan;
                    s.addBoardCard(
                      r,
                      WhiteboardCard(
                        id: _uuid.v4(),
                        title: 'AI plan summary',
                        body: plan.length > 600
                            ? '${plan.substring(0, 600)}...'
                            : plan,
                        type: 'AI',
                        createdAt: DateTime.now(),
                      ),
                    );
                  },
                  icon: const Icon(Icons.push_pin),
                  label: const Text('Pin AI plan'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (r.board.isEmpty)
            const EmptyState(
              icon: Icons.dashboard_customize,
              title: 'No whiteboard cards yet',
              subtitle:
              'Add meeting notes, risks, decisions, ideas or AI planning snippets.',
            ),
          GridView.count(
            crossAxisCount: MediaQuery.sizeOf(context).width > 700 ? 3 : 1,
            childAspectRatio: 1.8,
            physics: const NeverScrollableScrollPhysics(),
            shrinkWrap: true,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            children: r.board
                .map((b) => BoardCard(request: r, card: b))
                .toList(),
          ),
          Card(
            child: ExpansionTile(
              initiallyExpanded: false,
              leading: const Icon(Icons.account_tree),
              title: const Text(
                'Task Breakdown',
                style: TextStyle(fontWeight: FontWeight.w900),
              ),
              subtitle: Text('${linkedTasks.length} related tasks'),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (linkedTasks.isEmpty)
                        const Padding(
                          padding: EdgeInsets.only(bottom: 14),
                          child: Text(
                            'No tasks created from this request yet.',
                            style: TextStyle(color: _muted),
                          ),
                        )
                      else ...[
                        ...linkedTasks.map((task) {
                          final assignee = s.employee(task.assignedEmployeeId);
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: CircleAvatar(
                              child: Text('${task.order + 1}'),
                            ),
                            title: Text(task.title),
                            subtitle: Text(
                              '${enumLabel(task.status)} • ${assignee?.name ?? 'Unassigned'} • ${enumLabel(task.priority)}',
                            ),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => StoreProvider(
                                  store: s,
                                  child: TaskDetailsPage(taskId: task.id),
                                ),
                              ),
                            ),
                          );
                        }),
                        const Divider(),
                      ],
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: () => showCreateTasksChoice(context, r),
                          icon: const Icon(Icons.account_tree),
                          label: const Text('Create Tasks from Request'),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Card(
            child: ExpansionTile(
              initiallyExpanded: false,
              leading: const Icon(Icons.route),
              title: const Text(
                'Visits / Inspections',
                style: TextStyle(fontWeight: FontWeight.w900),
              ),
              subtitle: Text('${linkedVisits.length} related visits'),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: Column(
                    children: [
                      if (linkedVisits.isEmpty)
                        const Padding(
                          padding: EdgeInsets.only(bottom: 12),
                          child: Text(
                            'No visits created from this request yet.',
                            style: TextStyle(color: _muted),
                          ),
                        )
                      else
                        ...linkedVisits.map(
                          (visit) => ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.route),
                            title: Text(visit.title),
                            subtitle: Text(
                              '${enumLabel(visit.status)} • ${s.employee(visit.assignedEmployeeId)?.name ?? 'Unassigned'} • ${visit.location}',
                            ),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => StoreProvider(
                                  store: s,
                                  child: VisitDetailsPage(visitId: visit.id),
                                ),
                              ),
                            ),
                          ),
                        ),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: () => showCreateVisitSheet(context, r),
                          icon: const Icon(Icons.add_location_alt),
                          label: const Text('Create Visit from Request'),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

        ],
      ),
    );
  }
}

class BoardCard extends StatelessWidget {
  final OpsRequest request;
  final WhiteboardCard card;

  const BoardCard({super.key, required this.request, required this.card});

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  card.title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    color: _ink,
                  ),
                ),
              ),
              Chip(
                label: Text(card.type),
                visualDensity: VisualDensity.compact,
              ),
              IconButton(
                tooltip: 'View note details',
                onPressed: () =>
                    showBoardCardDetails(context, request: request, card: card),
                icon: const Icon(Icons.open_in_full, size: 20),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: Text(
              card.body,
              overflow: TextOverflow.fade,
              style: const TextStyle(color: _muted, height: 1.35),
            ),
          ),
          Text(
            DateFormat('MMM d, h:mm a').format(card.createdAt),
            style: const TextStyle(color: _muted, fontSize: 12),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Icon(
                card.approved ? Icons.verified : Icons.pending_outlined,
                size: 18,
                color: card.approved ? _green : _muted,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  card.approved ? 'Approved for AI' : 'Excluded from AI',
                  style: TextStyle(
                    color: card.approved ? _green : _muted,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
              ),
              Switch(
                value: card.approved,
                onChanged: (value) => StoreProvider.of(
                  context,
                ).setBoardCardApproval(request, card, value),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

class VisitsPage extends StatelessWidget {
  const VisitsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = StoreProvider.of(context);
    return PageShell(
      title: 'Visits',
      subtitle: 'Scheduled inspections and meetings',
      child: ListView(
        children: s.visits.map((v) {
          final e = s.employee(v.assignedEmployeeId);
          return Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          v.title,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      Chip(label: Text(enumLabel(v.status))),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      MiniPill(Icons.person, e?.name ?? 'Unassigned'),
                      MiniPill(Icons.place, v.location),
                      MiniPill(
                        Icons.schedule,
                        DateFormat('MMM d • h:mm a').format(v.scheduledAt),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (v.report.isNotEmpty || v.defects.isNotEmpty)
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: v.reportApproved,
                      title: const Text('Approved for AI planning'),
                      subtitle: Text(
                        v.reportApproved
                            ? 'This form/report can be used during planning.'
                            : 'This form/report is excluded from AI.',
                      ),
                      onChanged: (value) => s.setVisitReportApproval(v, value),
                    ),
                  Row(
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => StoreProvider(
                              store: s,
                              child: VisitDetailsPage(visitId: v.id),
                            ),
                          ),
                        ),
                        icon: const Icon(Icons.visibility),
                        label: const Text('Details'),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed: () => showReportSheet(context, v),
                        icon: const Icon(Icons.edit_note),
                        label: const Text('Report'),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.icon(
                        onPressed: () => s.taskFromVisit(v),
                        icon: const Icon(Icons.task_alt),
                        label: const Text('To Task'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class VisitDetailsPage extends StatefulWidget {
  final String visitId;

  const VisitDetailsPage({super.key, required this.visitId});

  @override
  State<VisitDetailsPage> createState() => _VisitDetailsPageState();
}

class _VisitDetailsPageState extends State<VisitDetailsPage> {
  bool generatingProposal = false;

  @override
  Widget build(BuildContext context) {
    final s = StoreProvider.of(context);
    final visit = s.visits
        .where((item) => item.id == widget.visitId)
        .firstOrNull;
    if (visit == null) {
      return const Scaffold(
        body: Center(child: Text('Visit no longer exists.')),
      );
    }
    final employee = s.employee(visit.assignedEmployeeId);
    final client = s.client(visit.clientId);
    final project = s.projects
        .where((item) => item.visitId == visit.id)
        .firstOrNull;

    return Scaffold(
      appBar: AppBar(title: const Text('Visit details')),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    visit.title,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      MiniPill(Icons.person, employee?.name ?? 'Unassigned'),
                      MiniPill(Icons.business, client.company),
                      MiniPill(Icons.place, visit.location),
                      MiniPill(Icons.info, enumLabel(visit.status)),
                    ],
                  ),
                  if (visit.description.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    ExpandableText(visit.description),
                  ],
                  if (visit.mapsUrl.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: () =>
                          openUrlSafely(context, Uri.parse(visit.mapsUrl)),
                      icon: const Icon(Icons.map),
                      label: const Text('Open in Google Maps'),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SectionTitle('Inspection Defects'),
          if (visit.defects.isEmpty)
            const EmptyState(
              icon: Icons.report_problem_outlined,
              title: 'No defects recorded',
              subtitle: 'Create a defect with text, photos, video, or voice.',
            )
          else
            ...visit.defects.map(
              (defect) => Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              defect.title,
                              style: const TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 16,
                              ),
                            ),
                          ),
                          Chip(label: Text(defect.severity)),
                        ],
                      ),
                      if (defect.description.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          defect.description,
                          style: const TextStyle(color: _muted),
                        ),
                      ],
                      if (defect.voiceTranscript.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          'Voice transcript: ${defect.voiceTranscript}',
                          style: const TextStyle(color: _muted),
                        ),
                      ],
                      if (defect.evidence.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: defect.evidence
                              .map(
                                (item) => Chip(
                                  avatar: Icon(switch (item.type) {
                                    EvidenceType.image => Icons.image,
                                    EvidenceType.video => Icons.videocam,
                                    EvidenceType.audio => Icons.mic,
                                    EvidenceType.file => Icons.attach_file,
                                  }, size: 16),
                                  label: Text(item.fileName),
                                ),
                              )
                              .toList(),
                        ),
                      ],
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          TextButton.icon(
                            onPressed: () => showDefectEditorSheet(
                              context,
                              visit: visit,
                              defect: defect,
                            ),
                            icon: const Icon(Icons.edit),
                            label: const Text('Edit'),
                          ),
                          TextButton.icon(
                            onPressed: () =>
                                s.deleteInspectionDefect(visit, defect),
                            icon: const Icon(Icons.delete_outline),
                            label: const Text('Delete'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => showDefectEditorSheet(context, visit: visit),
              icon: const Icon(Icons.add),
              label: const Text('Create New Defect'),
            ),
          ),
          const SectionTitle('Inspection form'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    visit.report.isEmpty
                        ? 'The assigned employee has not submitted the inspection form yet.'
                        : visit.report,
                    style: const TextStyle(color: _muted, height: 1.45),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => showReportSheet(context, visit),
                          icon: const Icon(Icons.edit_note),
                          label: Text(
                            visit.report.isEmpty ? 'Fill form' : 'Edit form',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (visit.report.isNotEmpty || visit.defects.isNotEmpty)
                        Expanded(
                          child: SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            value: visit.reportApproved,
                            title: const Text('Approved'),
                            onChanged: (value) =>
                                s.setVisitReportApproval(visit, value),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SectionTitle('AI Agent & Proposal'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (visit.proposal.isEmpty)
                    const Text(
                      'Approve the inspection, then let AI prepare the proposal, risks, tasks, and execution plan.',
                      style: TextStyle(color: _muted),
                    )
                  else
                    SelectableText(
                      visit.proposal,
                      style: const TextStyle(height: 1.45),
                    ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: generatingProposal || !visit.reportApproved
                          ? null
                          : () async {
                              setState(() => generatingProposal = true);
                              try {
                                await s.generateVisitProposal(visit);
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('AI proposal generated.'),
                                    ),
                                  );
                                }
                              } catch (error) {
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text(error.toString())),
                                  );
                                }
                              } finally {
                                if (mounted) {
                                  setState(() => generatingProposal = false);
                                }
                              }
                            },
                      icon: generatingProposal
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.auto_awesome),
                      label: Text(
                        visit.proposal.isEmpty
                            ? 'Generate AI Proposal'
                            : 'Regenerate Proposal',
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SectionTitle('Project'),
          if (project == null)
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: visit.reportApproved
                    ? () {
                        final created = s.convertVisitToProject(visit);
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => StoreProvider(
                              store: s,
                              child: ProjectDetailsPage(projectId: created.id),
                            ),
                          ),
                        );
                      }
                    : null,
                icon: const Icon(Icons.business_center),
                label: const Text('Convert Inspection to Project'),
              ),
            )
          else
            Card(
              child: ListTile(
                leading: const CircleAvatar(child: Icon(Icons.apartment)),
                title: Text(project.title),
                subtitle: Text(enumLabel(project.status)),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => StoreProvider(
                      store: s,
                      child: ProjectDetailsPage(projectId: project.id),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class ProjectDetailsPage extends StatelessWidget {
  final String projectId;

  const ProjectDetailsPage({super.key, required this.projectId});

  @override
  Widget build(BuildContext context) {
    final s = StoreProvider.of(context);
    final project = s.projects
        .where((item) => item.id == projectId)
        .firstOrNull;
    if (project == null) {
      return const Scaffold(
        body: Center(child: Text('Project no longer exists.')),
      );
    }
    final tasks = s.tasks.where((task) => task.projectId == project.id).toList()
      ..sort((a, b) => a.order.compareTo(b.order));
    final completed = tasks
        .where((task) => task.status == TaskStatus.done)
        .length;
    final invoices = s.purchaseInvoices
        .where((invoice) => invoice.projectId == project.id)
        .toList();
    final total = invoices.fold<double>(0, (sum, item) => sum + item.amount);
    final progress = tasks.isEmpty ? 0.0 : completed / tasks.length;

    return Scaffold(
      appBar: AppBar(title: const Text('Project details')),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          Text(
            project.title,
            style: const TextStyle(fontSize: 27, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 150,
            child: Row(
              children: [
                Expanded(
                  child: KpiCard(
                    'Completed',
                    '$completed',
                    Icons.check_circle,
                    _green,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: KpiCard(
                    'Remaining',
                    '${tasks.length - completed}',
                    Icons.pending_actions,
                    _orange,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: KpiCard(
                    'Purchase total',
                    total.toStringAsFixed(0),
                    Icons.receipt_long,
                    _blue,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          LinearProgressIndicator(value: progress, minHeight: 10),
          const SizedBox(height: 8),
          Text(
            '${(progress * 100).round()}% project complete • $completed of ${tasks.length} tasks done',
            style: const TextStyle(fontWeight: FontWeight.w800, color: _muted),
          ),
          const SectionTitle('Proposal'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: SelectableText(
                project.proposal.isEmpty
                    ? 'No AI proposal was generated before conversion.'
                    : project.proposal,
                style: const TextStyle(height: 1.45),
              ),
            ),
          ),
          const SectionTitle('Project Tasks'),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: () => showProjectTaskSheet(context, project),
              icon: const Icon(Icons.add_task),
              label: const Text('Create Project Task'),
            ),
          ),
          const SizedBox(height: 10),
          if (tasks.isEmpty)
            const EmptyState(
              icon: Icons.task_alt,
              title: 'No project tasks',
              subtitle: 'Create tasks from the parent request.',
            )
          else
            ...tasks.map(
              (task) => Card(
                child: ListTile(
                  leading: Icon(
                    task.status == TaskStatus.done
                        ? Icons.check_circle
                        : Icons.pending,
                    color: task.status == TaskStatus.done ? _green : _orange,
                  ),
                  title: Text(task.title),
                  subtitle: Text(
                    '${enumLabel(task.status)} • ${s.employee(task.assignedEmployeeId)?.name ?? 'Unassigned'}',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => StoreProvider(
                        store: s,
                        child: TaskDetailsPage(taskId: task.id),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          const SectionTitle('Purchase Invoices'),
          Card(
            color: _blue.withValues(alpha: .06),
            child: ListTile(
              leading: const CircleAvatar(child: Icon(Icons.calculate)),
              title: const Text('Project Purchase Total'),
              subtitle: Text('${invoices.length} invoices'),
              trailing: Text(
                total.toStringAsFixed(2),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  color: _blue,
                ),
              ),
            ),
          ),
          ...invoices.map(
            (invoice) => Card(
              child: ListTile(
                leading: const Icon(Icons.receipt_long),
                title: Text(invoice.vendor),
                subtitle: Text('${invoice.description} • ${invoice.status}'),
                trailing: Text(invoice.amount.toStringAsFixed(2)),
              ),
            ),
          ),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => showPurchaseInvoiceSheet(context, project),
              icon: const Icon(Icons.add),
              label: const Text('Add Purchase Invoice'),
            ),
          ),
        ],
      ),
    );
  }
}

class ProjectsPage extends StatelessWidget {
  const ProjectsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = StoreProvider.of(context);
    return PageShell(
      title: 'Projects',
      subtitle: 'All projects, progress, tasks and purchase totals',
      child: s.projects.isEmpty
          ? const EmptyState(
              icon: Icons.apartment_outlined,
              title: 'No projects yet',
              subtitle:
                  'Convert an approved inspection into a project to see it here.',
            )
          : ListView(
              children: s.projects.map((project) {
                final client = s.client(project.clientId);
                final tasks = s.tasks
                    .where((task) => task.projectId == project.id)
                    .toList();
                final completed = tasks
                    .where((task) => task.status == TaskStatus.done)
                    .length;
                final remaining = tasks.length - completed;
                final progress = tasks.isEmpty ? 0.0 : completed / tasks.length;
                final invoices = s.purchaseInvoices
                    .where((invoice) => invoice.projectId == project.id)
                    .toList();
                final total = invoices.fold<double>(
                  0,
                  (sum, invoice) => sum + invoice.amount,
                );
                return Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(24),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => StoreProvider(
                          store: s,
                          child: ProjectDetailsPage(projectId: project.id),
                        ),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const CircleAvatar(child: Icon(Icons.apartment)),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      project.title,
                                      style: const TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                    Text(
                                      '${client.company} • ${enumLabel(project.status)}',
                                      style: const TextStyle(color: _muted),
                                    ),
                                  ],
                                ),
                              ),
                              const Icon(Icons.chevron_right),
                            ],
                          ),
                          const SizedBox(height: 16),
                          LinearProgressIndicator(
                            value: progress,
                            minHeight: 9,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '${(progress * 100).round()}% complete',
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              MiniPill(
                                Icons.check_circle,
                                '$completed completed',
                                color: _green,
                              ),
                              MiniPill(
                                Icons.pending_actions,
                                '$remaining remaining',
                                color: _orange,
                              ),
                              MiniPill(
                                Icons.receipt_long,
                                '${invoices.length} invoices',
                              ),
                              MiniPill(
                                Icons.calculate,
                                'Total ${total.toStringAsFixed(2)}',
                                color: _purple,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
    );
  }
}

class TasksPage extends StatelessWidget {
  const TasksPage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = StoreProvider.of(context);
    return PageShell(
      title: 'Tasks',
      subtitle: 'Kanban execution board',
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: TaskStatus.values.map((status) {
          final list = s.tasks.where((t) => t.status == status).toList();
          return SizedBox(
            width: 310,
            child: Card(
              margin: const EdgeInsets.only(right: 12, bottom: 12),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            enumLabel(status),
                            style: const TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 17,
                            ),
                          ),
                        ),
                        CircleAvatar(
                          radius: 14,
                          child: Text(
                            '${list.length}',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Expanded(
                      child: ListView(
                        children: list.map((t) => TaskCard(t)).toList(),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class TaskCard extends StatelessWidget {
  final WorkTask t;

  const TaskCard(this.t, {super.key});

  @override
  Widget build(BuildContext context) {
    final s = StoreProvider.of(context);
    final e = s.employee(t.assignedEmployeeId);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => StoreProvider(
            store: s,
            child: TaskDetailsPage(taskId: t.id),
          ),
        ),
      ),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: _bg,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: _line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              t.title,
              style: const TextStyle(fontWeight: FontWeight.w900, color: _ink),
            ),
            const SizedBox(height: 8),
            ExpandableText(t.description),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              children: [
                MiniPill(Icons.person, e?.name ?? 'Unassigned'),
                MiniPill(
                  Icons.flag,
                  enumLabel(t.priority),
                  color: priorityColor(t.priority),
                ),
              ],
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<TaskStatus>(
              value: t.status,
              decoration: const InputDecoration(
                isDense: true,
                labelText: 'Move',
              ),
              items: TaskStatus.values
                  .map(
                    (x) =>
                        DropdownMenuItem(value: x, child: Text(enumLabel(x))),
                  )
                  .toList(),
              onChanged: (v) {
                if (v != null) s.moveTask(t, v);
              },
            ),
          ],
        ),
      ),
    );
  }
}

class TaskDetailsPage extends StatelessWidget {
  final String taskId;

  const TaskDetailsPage({super.key, required this.taskId});

  @override
  Widget build(BuildContext context) {
    final s = StoreProvider.of(context);
    final task = s.tasks.where((item) => item.id == taskId).firstOrNull;
    if (task == null) {
      return const Scaffold(
        body: Center(child: Text('Task no longer exists.')),
      );
    }
    final employee = s.employee(task.assignedEmployeeId);
    final client = s.clients
        .where((item) => item.id == task.clientId)
        .firstOrNull;
    final request = s.requests
        .where((item) => item.id == task.requestId)
        .firstOrNull;
    final visit = s.visits.where((item) => item.id == task.visitId).firstOrNull;

    return Scaffold(
      appBar: AppBar(title: const Text('Task details')),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    task.title,
                    style: const TextStyle(
                      fontSize: 25,
                      fontWeight: FontWeight.w900,
                      color: _ink,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    task.description.isEmpty
                        ? 'No task description.'
                        : task.description,
                    style: const TextStyle(color: _muted, height: 1.45),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      MiniPill(Icons.person, employee?.name ?? 'Unassigned'),
                      MiniPill(
                        Icons.business,
                        client?.company ?? 'Unknown client',
                      ),
                      MiniPill(
                        Icons.flag,
                        enumLabel(task.priority),
                        color: priorityColor(task.priority),
                      ),
                      MiniPill(
                        Icons.event,
                        task.dueAt == null
                            ? 'No due date'
                            : 'Due ${DateFormat('MMM d, yyyy').format(task.dueAt!)}',
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SectionTitle('Status'),
          DropdownButtonFormField<TaskStatus>(
            key: ValueKey(task.status),
            initialValue: task.status,
            decoration: const InputDecoration(labelText: 'Task status'),
            items: TaskStatus.values
                .map(
                  (status) => DropdownMenuItem(
                    value: status,
                    child: Text(enumLabel(status)),
                  ),
                )
                .toList(),
            onChanged: (status) {
              if (status != null) s.moveTask(task, status);
            },
          ),
          const SectionTitle('Assignment'),
          DropdownButtonFormField<String?>(
            key: ValueKey(task.assignedEmployeeId),
            initialValue: task.assignedEmployeeId,
            decoration: const InputDecoration(
              labelText: 'Assigned employee (optional)',
            ),
            items: [
              const DropdownMenuItem<String?>(
                value: null,
                child: Text('Unassigned'),
              ),
              ...s.employees.map(
                (employee) => DropdownMenuItem<String?>(
                  value: employee.id,
                  child: Text('${employee.name} • ${employee.role}'),
                ),
              ),
            ],
            onChanged: (employeeId) => s.assignTask(task, employeeId),
          ),
          const SectionTitle('Checklist'),
          Card(
            child: Column(
              children: task.checklist.isEmpty
                  ? const [
                      ListTile(
                        leading: Icon(Icons.checklist),
                        title: Text('No checklist items.'),
                      ),
                    ]
                  : task.checklist
                        .map(
                          (item) => ListTile(
                            leading: const Icon(Icons.radio_button_unchecked),
                            title: Text(item),
                          ),
                        )
                        .toList(),
            ),
          ),
          const SectionTitle('Files'),
          if (task.attachments.isEmpty)
            const Card(
              child: ListTile(
                leading: Icon(Icons.attach_file),
                title: Text('No files attached.'),
              ),
            )
          else
            Card(
              child: Column(
                children: task.attachments
                    .map(
                      (file) => ListTile(
                        leading: Icon(switch (file.type) {
                          EvidenceType.image => Icons.image,
                          EvidenceType.video => Icons.videocam,
                          EvidenceType.audio => Icons.audio_file,
                          EvidenceType.file => Icons.insert_drive_file,
                        }),
                        title: Text(file.fileName),
                        subtitle: Text(
                          '${(file.size / 1024).toStringAsFixed(1)} KB',
                        ),
                      ),
                    )
                    .toList(),
              ),
            ),
          const SectionTitle('Requirements'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (task.needsVisit)
                        const MiniPill(Icons.route, 'Needs visit'),
                      if (task.needsApproval)
                        const MiniPill(Icons.approval, 'Needs approval'),
                      if (task.needsMaterials)
                        const MiniPill(Icons.inventory_2, 'Needs materials'),
                      if (!task.needsVisit &&
                          !task.needsApproval &&
                          !task.needsMaterials)
                        const Text(
                          'No special requirements.',
                          style: TextStyle(color: _muted),
                        ),
                    ],
                  ),
                  if (task.notes.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    const Text(
                      'Notes',
                      style: TextStyle(fontWeight: FontWeight.w900),
                    ),
                    const SizedBox(height: 6),
                    Text(task.notes, style: const TextStyle(color: _muted)),
                  ],
                ],
              ),
            ),
          ),
          if (request != null || visit != null) ...[
            const SectionTitle('Linked work'),
            if (request != null)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.inbox),
                  title: Text(request.title),
                  subtitle: const Text('Source request'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => StoreProvider(
                        store: s,
                        child: RequestDetailsPage(requestId: request.id),
                      ),
                    ),
                  ),
                ),
              ),
            if (visit != null)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.route),
                  title: Text(visit.title),
                  subtitle: Text(
                    '${enumLabel(visit.status)} • ${visit.location}',
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class MorePage extends StatelessWidget {
  const MorePage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = StoreProvider.of(context);
    return PageShell(
      title: 'More',
      subtitle: 'Clients, employees and AI settings',
      child: ListView(
        children: [
          ListTile(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            tileColor: Colors.white,
            leading: const Icon(Icons.key),
            title: const Text('AI Settings'),
            subtitle: Text(
              s.openRouterKey.isEmpty
                  ? 'No API key saved'
                  : 'API key saved locally',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => showAiSettings(context),
          ),
          const SizedBox(height: 10),
          const SectionTitle('Employees'),
          ...s.employees.map(
            (e) => Card(
              child: ListTile(
                leading: const CircleAvatar(child: Icon(Icons.person)),
                title: Text(e.name),
                subtitle: Text('${e.role} • ${e.team} • ${e.phone}'),
              ),
            ),
          ),
          const SectionTitle('Clients'),
          ...s.clients.map(
            (c) => Card(
              child: ListTile(
                leading: const CircleAvatar(child: Icon(Icons.business)),
                title: Text(c.company),
                subtitle: Text('${c.name} • ${c.address}'),
              ),
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => s.resetDemo(),
            icon: const Icon(Icons.refresh),
            label: const Text('Reset demo data'),
          ),
        ],
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title, subtitle;

  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(26),
      child: Column(
        children: [
          Icon(icon, size: 46, color: _muted),
          const SizedBox(height: 8),
          Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18),
          ),
          const SizedBox(height: 5),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: const TextStyle(color: _muted),
          ),
        ],
      ),
    ),
  );
}

Future<void> openUrlSafely(BuildContext context, Uri uri) async {
  try {
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open Google Maps.')),
      );
    }
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Google Maps could not open. Fully restart the app and try again.',
          ),
        ),
      );
    }
  }
}

void showCreateVisitSheet(BuildContext context, OpsRequest request) {
  final s = StoreProvider.of(context);
  final title = TextEditingController(text: 'Inspection: ${request.title}');
  final description = TextEditingController(text: request.description);
  final location = TextEditingController(
    text: s.client(request.clientId).address,
  );
  final mapsUrl = TextEditingController();
  String? employeeId = request.assignedEmployeeId;
  DateTime scheduledAt = DateTime.now().add(const Duration(days: 1));
  bool improvingDescription = false;
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: _bg,
    builder: (sheetContext) => StatefulBuilder(
      builder: (sheetContext, setSheet) => Padding(
        padding: EdgeInsets.only(
          left: 18,
          right: 18,
          top: 18,
          bottom: MediaQuery.viewInsetsOf(sheetContext).bottom + 18,
        ),
        child: SizedBox(
          height: MediaQuery.sizeOf(sheetContext).height * .86,
          child: ListView(
            children: [
              const Text(
                'Create Visit from Request',
                style: TextStyle(fontSize: 23, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: title,
                decoration: const InputDecoration(labelText: 'Visit title *'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: description,
                minLines: 3,
                maxLines: 6,
                decoration: const InputDecoration(labelText: 'Description'),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: improvingDescription
                      ? null
                      : () async {
                          setSheet(() => improvingDescription = true);
                          try {
                            description.text = await s.assistTaskWriting(
                              request,
                              fieldName: 'وصف الزيارة أو المعاينة',
                              currentText: description.text,
                            );
                          } catch (error) {
                            if (sheetContext.mounted) {
                              ScaffoldMessenger.of(sheetContext).showSnackBar(
                                SnackBar(content: Text(error.toString())),
                              );
                            }
                          } finally {
                            if (sheetContext.mounted) {
                              setSheet(() => improvingDescription = false);
                            }
                          }
                        },
                  icon: improvingDescription
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.auto_awesome),
                  label: Text(
                    description.text.trim().isEmpty
                        ? 'AI Suggest Description'
                        : 'AI Improve Description',
                  ),
                ),
              ),
              DropdownButtonFormField<String?>(
                initialValue: employeeId,
                decoration: const InputDecoration(
                  labelText: 'Assigned employee (optional)',
                ),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('Unassigned'),
                  ),
                  ...s.employees.map(
                    (employee) => DropdownMenuItem<String?>(
                      value: employee.id,
                      child: Text('${employee.name} • ${employee.role}'),
                    ),
                  ),
                ],
                onChanged: (value) => employeeId = value,
              ),
              const SizedBox(height: 10),
              TextField(
                controller: location,
                decoration: const InputDecoration(
                  labelText: 'Location / address *',
                  prefixIcon: Icon(Icons.place),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: mapsUrl,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(
                  labelText: 'Google Maps shared link',
                  hintText: 'Paste the selected place link here',
                  prefixIcon: Icon(Icons.map),
                ),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () async {
                  final query = Uri.encodeComponent(location.text.trim());
                  final uri = Uri.parse(
                    mapsUrl.text.trim().isNotEmpty
                        ? mapsUrl.text.trim()
                        : 'https://www.google.com/maps/search/?api=1&query=$query',
                  );
                  await openUrlSafely(sheetContext, uri);
                },
                icon: const Icon(Icons.map_outlined),
                label: const Text('Choose / Verify on Google Maps'),
              ),
              const Text(
                'After selecting the place in Google Maps, paste its shared link above.',
                style: TextStyle(color: _muted, fontSize: 12),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () async {
                  final date = await showDatePicker(
                    context: sheetContext,
                    initialDate: scheduledAt,
                    firstDate: DateTime.now(),
                    lastDate: DateTime.now().add(const Duration(days: 3650)),
                  );
                  if (date == null || !sheetContext.mounted) return;
                  final time = await showTimePicker(
                    context: sheetContext,
                    initialTime: TimeOfDay.fromDateTime(scheduledAt),
                  );
                  if (time != null) {
                    setSheet(() {
                      scheduledAt = DateTime(
                        date.year,
                        date.month,
                        date.day,
                        time.hour,
                        time.minute,
                      );
                    });
                  }
                },
                icon: const Icon(Icons.schedule),
                label: Text(
                  DateFormat('MMM d, yyyy • h:mm a').format(scheduledAt),
                ),
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: () {
                  if (title.text.trim().isEmpty ||
                      location.text.trim().isEmpty) {
                    return;
                  }
                  s.addVisitFromRequest(
                    request,
                    Visit(
                      id: _uuid.v4(),
                      title: title.text.trim(),
                      description: description.text.trim(),
                      requestId: request.id,
                      clientId: request.clientId,
                      assignedEmployeeId: employeeId,
                      location: location.text.trim(),
                      mapsUrl: mapsUrl.text.trim(),
                      scheduledAt: scheduledAt,
                      status: VisitStatus.scheduled,
                    ),
                  );
                  Navigator.pop(sheetContext);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Visit created from request.'),
                    ),
                  );
                },
                icon: const Icon(Icons.add_location_alt),
                label: const Text('Create Visit'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

Future<void> showCreateTasksChoice(
  BuildContext context,
  OpsRequest request,
) async {
  final s = StoreProvider.of(context);
  final choice = await showModalBottomSheet<String>(
    context: context,
    useSafeArea: true,
    backgroundColor: _bg,
    builder: (sheetContext) => Padding(
      padding: const EdgeInsets.all(18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Create Tasks from Request',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 8),
          const Text(
            'Keep this request as the parent and choose how to create its child tasks.',
            style: TextStyle(color: _muted),
          ),
          const SizedBox(height: 16),
          Card(
            child: ListTile(
              leading: const CircleAvatar(child: Icon(Icons.task_alt)),
              title: const Text('Create Single Task'),
              subtitle: const Text('Create one task using the request data.'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.pop(sheetContext, 'single'),
            ),
          ),
          Card(
            child: ListTile(
              leading: const CircleAvatar(child: Icon(Icons.account_tree)),
              title: const Text('Split into Multiple Tasks'),
              subtitle: const Text('Prepare, assign, and reorder task drafts.'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.pop(sheetContext, 'multiple'),
            ),
          ),
        ],
      ),
    ),
  );
  if (!context.mounted || choice == null) return;
  if (choice == 'single') {
    final draft = await showTaskDraftEditor(
      context,
      store: s,
      request: request,
      draft: TaskDraft(
        id: _uuid.v4(),
        requestId: request.id,
        title: request.title,
        description: request.description,
        assignedEmployeeId: request.assignedEmployeeId,
        priority: request.priority,
        dueDate: DateTime.now().add(const Duration(days: 2)),
        notes: '',
        order: 0,
      ),
      order: 0,
    );
    if (draft != null && context.mounted) {
      final count = s.createTasksFromDrafts(request, [draft]);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$count task created from this request.')),
      );
    }
  } else {
    await showTaskBreakdownSheet(context, request);
  }
}

Future<void> showTaskBreakdownSheet(
  BuildContext context,
  OpsRequest request,
) async {
  final s = StoreProvider.of(context);
  final drafts = <TaskDraft>[];
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: _bg,
    builder: (sheetContext) => StatefulBuilder(
      builder: (sheetContext, setSheet) {
        final canCreate =
            drafts.isNotEmpty &&
            drafts.every((draft) => draft.title.trim().isNotEmpty);
        void normalizeOrder() {
          for (var i = 0; i < drafts.length; i++) {
            drafts[i] = drafts[i].copyWith(order: i);
          }
        }

        Future<void> addOrEdit({int? index}) async {
          final draft = await showTaskDraftEditor(
            sheetContext,
            store: s,
            request: request,
            draft: index == null ? null : drafts[index],
            order: index ?? drafts.length,
          );
          if (draft == null) return;
          setSheet(() {
            if (index == null) {
              drafts.add(draft);
            } else {
              drafts[index] = draft;
            }
            normalizeOrder();
          });
        }

        return SizedBox(
          height: MediaQuery.sizeOf(sheetContext).height * .9,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Task Breakdown',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Cancel',
                      onPressed: () => Navigator.pop(sheetContext),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                Text(request.title, style: const TextStyle(color: _muted)),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () => addOrEdit(),
                  icon: const Icon(Icons.add),
                  label: const Text('Add Task Draft'),
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: drafts.isEmpty
                      ? const EmptyState(
                          icon: Icons.account_tree,
                          title: 'No task drafts yet',
                          subtitle: 'Add a draft to start the breakdown.',
                        )
                      : ReorderableListView.builder(
                          itemCount: drafts.length,
                          onReorder: (oldIndex, newIndex) {
                            setSheet(() {
                              if (newIndex > oldIndex) newIndex--;
                              final item = drafts.removeAt(oldIndex);
                              drafts.insert(newIndex, item);
                              normalizeOrder();
                            });
                          },
                          itemBuilder: (_, index) {
                            final draft = drafts[index];
                            final employee = s.employee(
                              draft.assignedEmployeeId,
                            );
                            return Card(
                              key: ValueKey(draft.id),
                              margin: const EdgeInsets.only(bottom: 10),
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        CircleAvatar(
                                          radius: 15,
                                          child: Text('${index + 1}'),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            draft.title.isEmpty
                                                ? 'Title required'
                                                : draft.title,
                                            style: TextStyle(
                                              fontWeight: FontWeight.w900,
                                              color: draft.title.isEmpty
                                                  ? _red
                                                  : _ink,
                                            ),
                                          ),
                                        ),
                                        ReorderableDragStartListener(
                                          index: index,
                                          child: const Padding(
                                            padding: EdgeInsets.all(8),
                                            child: Icon(Icons.drag_handle),
                                          ),
                                        ),
                                      ],
                                    ),
                                    if (draft.description.isNotEmpty) ...[
                                      const SizedBox(height: 8),
                                      ExpandableText(draft.description),
                                    ],
                                    const SizedBox(height: 10),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 8,
                                      children: [
                                        MiniPill(
                                          Icons.person,
                                          employee?.name ?? 'Unassigned',
                                        ),
                                        MiniPill(
                                          Icons.flag,
                                          enumLabel(draft.priority),
                                          color: priorityColor(draft.priority),
                                        ),
                                        MiniPill(
                                          Icons.event,
                                          draft.dueDate == null
                                              ? 'No due date'
                                              : DateFormat(
                                                  'MMM d, yyyy',
                                                ).format(draft.dueDate!),
                                        ),
                                        if (draft.attachments.isNotEmpty)
                                          MiniPill(
                                            Icons.attach_file,
                                            '${draft.attachments.length} files',
                                          ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.end,
                                      children: [
                                        TextButton.icon(
                                          onPressed: () =>
                                              addOrEdit(index: index),
                                          icon: const Icon(Icons.edit),
                                          label: const Text('Edit'),
                                        ),
                                        TextButton.icon(
                                          onPressed: () => setSheet(() {
                                            drafts.removeAt(index);
                                            normalizeOrder();
                                          }),
                                          icon: const Icon(
                                            Icons.delete_outline,
                                          ),
                                          label: const Text('Delete'),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(sheetContext),
                        child: const Text('Cancel'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: FilledButton.icon(
                        onPressed: !canCreate
                            ? null
                            : () {
                                final count = s.createTasksFromDrafts(
                                  request,
                                  drafts,
                                );
                                Navigator.pop(sheetContext);
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      '$count tasks created from this request.',
                                    ),
                                  ),
                                );
                              },
                        icon: const Icon(Icons.done_all),
                        label: const Text('Create All Tasks'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

Future<TaskDraft?> showTaskDraftEditor(
  BuildContext context, {
  required Store store,
  required OpsRequest request,
  TaskDraft? draft,
  required int order,
}) {
  final title = TextEditingController(text: draft?.title ?? '');
  final description = TextEditingController(text: draft?.description ?? '');
  final notes = TextEditingController(text: draft?.notes ?? '');
  String? employeeId = draft?.assignedEmployeeId;
  Priority priority = draft?.priority ?? request.priority;
  DateTime? dueDate = draft?.dueDate;
  bool needsVisit = draft?.needsVisit ?? false;
  bool needsApproval = draft?.needsApproval ?? false;
  bool needsMaterials = draft?.needsMaterials ?? false;
  bool improvingDescription = false;
  bool improvingNotes = false;
  final attachments = <DefectEvidence>[...?draft?.attachments];

  return showModalBottomSheet<TaskDraft>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: _bg,
    builder: (editorContext) => StatefulBuilder(
      builder: (editorContext, setEditor) => Padding(
        padding: EdgeInsets.only(
          left: 18,
          right: 18,
          top: 18,
          bottom: MediaQuery.viewInsetsOf(editorContext).bottom + 18,
        ),
        child: ListView(
          shrinkWrap: true,
          children: [
            Text(
              draft == null ? 'Add Task Draft' : 'Edit Task Draft',
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: title,
              decoration: const InputDecoration(labelText: 'Task title *'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: description,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(labelText: 'Description'),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: improvingDescription
                    ? null
                    : () async {
                        setEditor(() => improvingDescription = true);
                        try {
                          description.text = await store.assistTaskWriting(
                            request,
                            fieldName: 'وصف التاسك',
                            currentText: description.text,
                          );
                        } catch (error) {
                          if (editorContext.mounted) {
                            ScaffoldMessenger.of(editorContext).showSnackBar(
                              SnackBar(content: Text(error.toString())),
                            );
                          }
                        } finally {
                          if (editorContext.mounted) {
                            setEditor(() => improvingDescription = false);
                          }
                        }
                      },
                icon: improvingDescription
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.auto_awesome),
                label: Text(
                  description.text.trim().isEmpty
                      ? 'AI Suggest Description'
                      : 'AI Improve Description',
                ),
              ),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String?>(
              initialValue: employeeId,
              decoration: const InputDecoration(
                labelText: 'Assigned employee (optional)',
              ),
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('Unassigned'),
                ),
                ...store.employees.map(
                  (employee) => DropdownMenuItem<String?>(
                    value: employee.id,
                    child: Text('${employee.name} • ${employee.role}'),
                  ),
                ),
              ],
              onChanged: (value) => employeeId = value,
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<Priority>(
              initialValue: priority,
              decoration: const InputDecoration(labelText: 'Priority'),
              items: Priority.values
                  .map(
                    (value) => DropdownMenuItem(
                      value: value,
                      child: Text(enumLabel(value)),
                    ),
                  )
                  .toList(),
              onChanged: (value) {
                if (value != null) priority = value;
              },
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () async {
                final selected = await showDatePicker(
                  context: editorContext,
                  initialDate:
                      dueDate ?? DateTime.now().add(const Duration(days: 2)),
                  firstDate: DateTime.now(),
                  lastDate: DateTime.now().add(const Duration(days: 3650)),
                );
                if (selected != null) setEditor(() => dueDate = selected);
              },
              icon: const Icon(Icons.event),
              label: Text(
                dueDate == null
                    ? 'Due date (optional)'
                    : 'Due ${DateFormat('MMM d, yyyy').format(dueDate!)}',
              ),
            ),
            if (dueDate != null)
              TextButton(
                onPressed: () => setEditor(() => dueDate = null),
                child: const Text('Clear due date'),
              ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: needsVisit,
              title: const Text('Needs visit'),
              onChanged: (value) => setEditor(() => needsVisit = value),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: needsApproval,
              title: const Text('Needs approval'),
              onChanged: (value) => setEditor(() => needsApproval = value),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: needsMaterials,
              title: const Text('Needs materials'),
              onChanged: (value) => setEditor(() => needsMaterials = value),
            ),
            TextField(
              controller: notes,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(labelText: 'Notes'),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: improvingNotes
                    ? null
                    : () async {
                        setEditor(() => improvingNotes = true);
                        try {
                          notes.text = await store.assistTaskWriting(
                            request,
                            fieldName: 'ملاحظات التاسك',
                            currentText: notes.text,
                          );
                        } catch (error) {
                          if (editorContext.mounted) {
                            ScaffoldMessenger.of(editorContext).showSnackBar(
                              SnackBar(content: Text(error.toString())),
                            );
                          }
                        } finally {
                          if (editorContext.mounted) {
                            setEditor(() => improvingNotes = false);
                          }
                        }
                      },
                icon: improvingNotes
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.auto_awesome),
                label: Text(
                  notes.text.trim().isEmpty
                      ? 'AI Suggest Notes'
                      : 'AI Improve Notes',
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text('Task files', style: TextStyle(fontWeight: FontWeight.w900)),
            OutlinedButton.icon(
              onPressed: () async {
                final result = await FilePicker.pickFiles(allowMultiple: true);
                if (result == null || !editorContext.mounted) return;
                setEditor(() {
                  attachments.addAll(
                    result.files.map(
                      (file) => DefectEvidence(
                        id: _uuid.v4(),
                        fileName: file.name,
                        type: evidenceTypeForFileName(file.name),
                        size: file.size,
                      ),
                    ),
                  );
                });
              },
              icon: const Icon(Icons.attach_file),
              label: const Text('Add Files'),
            ),
            ...attachments.map(
              (file) => ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.insert_drive_file),
                title: Text(file.fileName),
                subtitle: Text('${(file.size / 1024).toStringAsFixed(1)} KB'),
                trailing: IconButton(
                  onPressed: () => setEditor(() => attachments.remove(file)),
                  icon: const Icon(Icons.close),
                ),
              ),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: () {
                Navigator.pop(
                  editorContext,
                  TaskDraft(
                    id: draft?.id ?? _uuid.v4(),
                    requestId: request.id,
                    title: title.text.trim(),
                    description: description.text.trim(),
                    assignedEmployeeId: employeeId,
                    priority: priority,
                    dueDate: dueDate,
                    needsVisit: needsVisit,
                    needsApproval: needsApproval,
                    needsMaterials: needsMaterials,
                    notes: notes.text.trim(),
                    order: order,
                    attachments: attachments,
                  ),
                );
              },
              icon: const Icon(Icons.save),
              label: const Text('Save Draft'),
            ),
          ],
        ),
      ),
    ),
  );
}

void showRequestSheet(BuildContext context) {
  final s = StoreProvider.of(context);
  final title = TextEditingController();
  final desc = TextEditingController();
  String clientId = s.clients.first.id;
  final employeeIds = <String>[];
  String category = 'General';
  Priority priority = Priority.medium;
  bool needVisit = true;
  bool improvingTitle = false;
  bool improvingDescription = false;
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: _bg,
    builder: (_) => StatefulBuilder(
      builder: (context, setSheet) => Padding(
        padding: EdgeInsets.only(
          left: 18,
          right: 18,
          top: 18,
          bottom: MediaQuery.viewInsetsOf(context).bottom + 18,
        ),
        child: ListView(
          shrinkWrap: true,
          children: [
            const Text(
              'Create Request',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w900,
                color: _ink,
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: title,
              decoration: const InputDecoration(labelText: 'Request title'),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: improvingTitle
                    ? null
                    : () async {
                        setSheet(() => improvingTitle = true);
                        final draftRequest = OpsRequest(
                          id: 'draft',
                          title: title.text.trim().isEmpty
                              ? 'طلب جديد'
                              : title.text.trim(),
                          description: desc.text.trim(),
                          category: category,
                          clientId: clientId,
                          assignedEmployeeId: employeeIds.firstOrNull,
                          assignedEmployeeIds: employeeIds,
                          priority: priority,
                          status: RequestStatus.newRequest,
                          needVisit: needVisit,
                          createdAt: DateTime.now(),
                        );
                        try {
                          title.text = await s.assistTaskWriting(
                            draftRequest,
                            fieldName:
                                'عنوان الطلب. أعد عنوانًا واحدًا قصيرًا وواضحًا بدون شرح',
                            currentText: title.text,
                          );
                        } catch (error) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(error.toString())),
                            );
                          }
                        } finally {
                          if (context.mounted) {
                            setSheet(() => improvingTitle = false);
                          }
                        }
                      },
                icon: improvingTitle
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.auto_awesome),
                label: Text(
                  title.text.trim().isEmpty
                      ? 'AI Suggest Title'
                      : 'AI Improve Title',
                ),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: desc,
              minLines: 3,
              maxLines: 5,
              decoration: const InputDecoration(
                labelText: 'What do you want to do?',
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: improvingDescription
                    ? null
                    : () async {
                        setSheet(() => improvingDescription = true);
                        final draftRequest = OpsRequest(
                          id: 'draft',
                          title: title.text.trim().isEmpty
                              ? 'طلب جديد'
                              : title.text.trim(),
                          description: desc.text.trim(),
                          category: category,
                          clientId: clientId,
                          assignedEmployeeId: employeeIds.firstOrNull,
                          assignedEmployeeIds: employeeIds,
                          priority: priority,
                          status: RequestStatus.newRequest,
                          needVisit: needVisit,
                          createdAt: DateTime.now(),
                        );
                        try {
                          desc.text = await s.assistTaskWriting(
                            draftRequest,
                            fieldName:
                                'وصف الطلب، مع توضيح الهدف والنطاق والنتيجة المطلوبة',
                            currentText: desc.text,
                          );
                        } catch (error) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(error.toString())),
                            );
                          }
                        } finally {
                          if (context.mounted) {
                            setSheet(() => improvingDescription = false);
                          }
                        }
                      },
                icon: improvingDescription
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.auto_awesome),
                label: Text(
                  desc.text.trim().isEmpty
                      ? 'AI Suggest Description'
                      : 'AI Improve Description',
                ),
              ),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              value: clientId,
              decoration: const InputDecoration(labelText: 'Client'),
              items: s.clients
                  .map(
                    (c) =>
                        DropdownMenuItem(value: c.id, child: Text(c.company)),
                  )
                  .toList(),
              onChanged: (v) => setSheet(() => clientId = v!),
            ),
            const SizedBox(height: 10),
            const Text(
              'Assign employees (optional)',
              style: TextStyle(fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: s.employees.map((employee) {
                final selected = employeeIds.contains(employee.id);
                return FilterChip(
                  selected: selected,
                  avatar: const Icon(Icons.person, size: 18),
                  label: Text(employee.name),
                  onSelected: (value) => setSheet(() {
                    if (value) {
                      employeeIds.add(employee.id);
                    } else {
                      employeeIds.remove(employee.id);
                    }
                  }),
                );
              }).toList(),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    value: category,
                    decoration: const InputDecoration(labelText: 'Category'),
                    items:
                        [
                              'General',
                              'Sales',
                              'Maintenance',
                              'Construction',
                              'Audit',
                              'HR',
                              'IT Support',
                            ]
                            .map(
                              (x) => DropdownMenuItem(value: x, child: Text(x)),
                            )
                            .toList(),
                    onChanged: (v) => setSheet(() => category = v!),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: DropdownButtonFormField<Priority>(
                    value: priority,
                    decoration: const InputDecoration(labelText: 'Priority'),
                    items: Priority.values
                        .map(
                          (x) => DropdownMenuItem(
                            value: x,
                            child: Text(enumLabel(x)),
                          ),
                        )
                        .toList(),
                    onChanged: (v) => setSheet(() => priority = v!),
                  ),
                ),
              ],
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: needVisit,
              title: const Text('Needs visit / inspection'),
              onChanged: (v) => setSheet(() => needVisit = v),
            ),
            FilledButton.icon(
              onPressed: () {
                if (title.text.trim().isEmpty) return;
                s.addRequest(
                  OpsRequest(
                    id: _uuid.v4(),
                    title: title.text.trim(),
                    description: desc.text.trim(),
                    category: category,
                    clientId: clientId,
                    assignedEmployeeId: employeeIds.firstOrNull,
                    assignedEmployeeIds: employeeIds,
                    priority: priority,
                    status: RequestStatus.newRequest,
                    needVisit: needVisit,
                    createdAt: DateTime.now(),
                  ),
                );
                Navigator.pop(context);
              },
              icon: const Icon(Icons.add),
              label: const Text('Create Request'),
            ),
          ],
        ),
      ),
    ),
  );
}

void showBoardCardDetails(
  BuildContext context, {
  required OpsRequest request,
  required WhiteboardCard card,
}) {
  final store = StoreProvider.of(context);
  var approved = card.approved;
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: _bg,
    builder: (sheetContext) => StatefulBuilder(
      builder: (sheetContext, setSheet) => SizedBox(
        height: MediaQuery.sizeOf(sheetContext).height * .82,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      card.title,
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(sheetContext),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  MiniPill(Icons.label, card.type),
                  MiniPill(
                    Icons.schedule,
                    DateFormat('MMM d, yyyy • h:mm a').format(card.createdAt),
                  ),
                  MiniPill(
                    approved ? Icons.verified : Icons.pending_outlined,
                    approved ? 'Approved for AI' : 'Excluded from AI',
                    color: approved ? _green : _muted,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Note details',
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () {
                      Navigator.pop(sheetContext);
                      showBoardSheet(context, request, existingCard: card);
                    },
                    icon: const Icon(Icons.edit, size: 18),
                    label: const Text('Edit'),
                  ),
                  TextButton.icon(
                    onPressed: () {
                      store.deleteBoardCard(request, card);
                      Navigator.pop(sheetContext);
                    },
                    icon: const Icon(Icons.delete_outline, size: 18),
                    label: const Text('Delete'),
                    style: TextButton.styleFrom(foregroundColor: _red),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Expanded(
                child: Card(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: SelectableText(
                      card.body.isEmpty ? 'No note details.' : card.body,
                      style: const TextStyle(height: 1.55, fontSize: 16),
                    ),
                  ),
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: approved,
                title: const Text('Approved for AI planning'),
                subtitle: const Text(
                  'Only approved notes are included in the generated plan.',
                ),
                onChanged: (value) {
                  store.setBoardCardApproval(request, card, value);
                  setSheet(() => approved = value);
                },
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

void showBoardSheet(
  BuildContext context,
  OpsRequest r, {
  WhiteboardCard? existingCard,
}) {
  final s = StoreProvider.of(context);
  final title = TextEditingController(text: existingCard?.title ?? '');
  final body = TextEditingController(text: existingCard?.body ?? '');
  String type = existingCard?.type ?? 'Idea';
  bool approved = existingCard?.approved ?? false;
  bool improvingNotes = false;
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: _bg,
    builder: (_) => StatefulBuilder(
      builder: (context, setSheet) => Padding(
        padding: EdgeInsets.only(
          left: 18,
          right: 18,
          top: 18,
          bottom: MediaQuery.viewInsetsOf(context).bottom + 18,
        ),
        child: ListView(
          shrinkWrap: true,
          children: [
            Text(
              existingCard == null
                  ? 'Add whiteboard card'
                  : 'Edit whiteboard card',
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: type,
              decoration: const InputDecoration(labelText: 'Type'),
              items: [
                'Idea',
                'Decision',
                'Risk',
                'Question',
                'Meeting',
                'AI',
              ].map((x) => DropdownMenuItem(value: x, child: Text(x))).toList(),
              onChanged: (v) => setSheet(() => type = v!),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: title,
              decoration: const InputDecoration(labelText: 'Title'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: body,
              minLines: 4,
              maxLines: 8,
              decoration: const InputDecoration(labelText: 'Notes'),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: improvingNotes
                    ? null
                    : () async {
                        setSheet(() => improvingNotes = true);
                        try {
                          body.text = await s.assistTaskWriting(
                            r,
                            fieldName: 'ملاحظات الطلب من نوع $type',
                            currentText: body.text,
                          );
                        } catch (error) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(error.toString())),
                            );
                          }
                        } finally {
                          if (context.mounted) {
                            setSheet(() => improvingNotes = false);
                          }
                        }
                      },
                icon: improvingNotes
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.auto_awesome),
                label: Text(
                  body.text.trim().isEmpty
                      ? 'AI Suggest Note'
                      : 'AI Improve Note',
                ),
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: approved,
              title: const Text('Approved for AI planning'),
              subtitle: const Text(
                'Only approved cards are included when AI plans or re-plans.',
              ),
              onChanged: (value) => setSheet(() => approved = value),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () {
                final card = WhiteboardCard(
                  id: existingCard?.id ?? _uuid.v4(),
                  title: title.text.trim().isEmpty ? type : title.text.trim(),
                  body: body.text.trim(),
                  type: type,
                  createdAt: existingCard?.createdAt ?? DateTime.now(),
                  approved: approved,
                );
                if (existingCard == null) {
                  s.addBoardCard(r, card);
                } else {
                  s.updateBoardCard(r, card);
                }
                Navigator.pop(context);
              },
              icon: const Icon(Icons.add),
              label: Text(existingCard == null ? 'Add card' : 'Save changes'),
            ),
          ],
        ),
      ),
    ),
  );
}

void showDefectEditorSheet(
  BuildContext context, {
  required Visit visit,
  InspectionDefect? defect,
}) {
  final store = StoreProvider.of(context);
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: _bg,
    builder: (_) =>
        DefectEditorSheet(store: store, visit: visit, defect: defect),
  );
}

class DefectEditorSheet extends StatefulWidget {
  final Store store;
  final Visit visit;
  final InspectionDefect? defect;

  const DefectEditorSheet({
    super.key,
    required this.store,
    required this.visit,
    this.defect,
  });

  @override
  State<DefectEditorSheet> createState() => _DefectEditorSheetState();
}

class _DefectEditorSheetState extends State<DefectEditorSheet> {
  late final TextEditingController title;
  late final TextEditingController description;
  late final TextEditingController transcript;
  late String severity;
  late List<DefectEvidence> evidence;
  final speech = SpeechToText();
  bool speechReady = false;
  bool listening = false;
  bool improvingDescription = false;

  @override
  void initState() {
    super.initState();
    title = TextEditingController(text: widget.defect?.title ?? '');
    description = TextEditingController(text: widget.defect?.description ?? '');
    transcript = TextEditingController(
      text: widget.defect?.voiceTranscript ?? '',
    );
    severity = widget.defect?.severity ?? 'Medium';
    evidence = [...?widget.defect?.evidence];
  }

  @override
  void dispose() {
    speech.stop();
    title.dispose();
    description.dispose();
    transcript.dispose();
    super.dispose();
  }

  EvidenceType evidenceType(String fileName) {
    final extension = fileName.split('.').last.toLowerCase();
    if (['jpg', 'jpeg', 'png', 'gif', 'webp'].contains(extension)) {
      return EvidenceType.image;
    }
    if (['mp4', 'mov', 'webm', 'avi'].contains(extension)) {
      return EvidenceType.video;
    }
    if (['mp3', 'wav', 'm4a', 'aac', 'ogg'].contains(extension)) {
      return EvidenceType.audio;
    }
    return EvidenceType.file;
  }

  Future<void> pickEvidence() async {
    final result = await FilePicker.pickFiles(
      allowMultiple: true,
      type: FileType.custom,
      allowedExtensions: const [
        'jpg',
        'jpeg',
        'png',
        'gif',
        'webp',
        'mp4',
        'mov',
        'webm',
        'avi',
        'mp3',
        'wav',
        'm4a',
        'aac',
        'ogg',
      ],
    );
    if (result == null || !mounted) return;
    setState(() {
      evidence.addAll(
        result.files.map(
          (file) => DefectEvidence(
            id: _uuid.v4(),
            fileName: file.name,
            type: evidenceType(file.name),
            size: file.size,
          ),
        ),
      );
    });
  }

  Future<void> toggleSpeech() async {
    if (listening) {
      await speech.stop();
      if (mounted) setState(() => listening = false);
      return;
    }
    if (!speechReady) {
      speechReady = await speech.initialize(
        onStatus: (status) {
          if (mounted && status == 'done') setState(() => listening = false);
        },
        onError: (_) {
          if (mounted) setState(() => listening = false);
        },
      );
    }
    if (!speechReady) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Speech recognition is unavailable in this browser.'),
          ),
        );
      }
      return;
    }
    setState(() => listening = true);
    await speech.listen(
      onResult: (result) {
        transcript.text = result.recognizedWords;
        transcript.selection = TextSelection.collapsed(
          offset: transcript.text.length,
        );
        if (mounted) setState(() {});
      },
    );
  }

  void saveDefect() {
    if (title.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Defect title is required.')),
      );
      return;
    }
    widget.store.saveInspectionDefect(
      widget.visit,
      InspectionDefect(
        id: widget.defect?.id ?? _uuid.v4(),
        title: title.text.trim(),
        description: description.text.trim(),
        severity: severity,
        voiceTranscript: transcript.text.trim(),
        evidence: evidence,
        createdAt: widget.defect?.createdAt ?? DateTime.now(),
      ),
    );
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(
      left: 18,
      right: 18,
      top: 18,
      bottom: MediaQuery.viewInsetsOf(context).bottom + 18,
    ),
    child: SizedBox(
      height: MediaQuery.sizeOf(context).height * .86,
      child: ListView(
        children: [
          Text(
            widget.defect == null ? 'Create New Defect' : 'Edit Defect',
            style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: title,
            decoration: const InputDecoration(labelText: 'Defect title *'),
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            initialValue: severity,
            decoration: const InputDecoration(labelText: 'Severity'),
            items: const ['Low', 'Medium', 'High', 'Critical']
                .map(
                  (value) => DropdownMenuItem(value: value, child: Text(value)),
                )
                .toList(),
            onChanged: (value) {
              if (value != null) severity = value;
            },
          ),
          const SizedBox(height: 10),
          TextField(
            controller: description,
            minLines: 3,
            maxLines: 6,
            decoration: const InputDecoration(labelText: 'Description'),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: improvingDescription
                  ? null
                  : () async {
                      final request = widget.store.requests
                          .where((item) => item.id == widget.visit.requestId)
                          .firstOrNull;
                      if (request == null) return;
                      setState(() => improvingDescription = true);
                      try {
                        description.text = await widget.store.assistTaskWriting(
                          request,
                          fieldName:
                              'وصف العيب في المعاينة. عنوان العيب: ${title.text.trim().isEmpty ? 'غير محدد' : title.text.trim()}، درجة الخطورة: $severity',
                          currentText: description.text,
                        );
                      } catch (error) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(error.toString())),
                          );
                        }
                      } finally {
                        if (mounted) {
                          setState(() => improvingDescription = false);
                        }
                      }
                    },
              icon: improvingDescription
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.auto_awesome),
              label: Text(
                description.text.trim().isEmpty
                    ? 'AI Suggest Description'
                    : 'AI Improve Description',
              ),
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'Photos, video, and audio',
            style: TextStyle(fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: pickEvidence,
            icon: const Icon(Icons.attach_file),
            label: const Text('Add Media Evidence'),
          ),
          if (evidence.isNotEmpty)
            ...evidence.map(
              (item) => ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(switch (item.type) {
                  EvidenceType.image => Icons.image,
                  EvidenceType.video => Icons.videocam,
                  EvidenceType.audio => Icons.audio_file,
                  EvidenceType.file => Icons.insert_drive_file,
                }),
                title: Text(item.fileName),
                subtitle: Text('${(item.size / 1024).toStringAsFixed(1)} KB'),
                trailing: IconButton(
                  onPressed: () => setState(() => evidence.remove(item)),
                  icon: const Icon(Icons.close),
                ),
              ),
            ),
          const SizedBox(height: 10),
          TextField(
            controller: transcript,
            minLines: 2,
            maxLines: 5,
            decoration: const InputDecoration(labelText: 'Voice transcript'),
          ),
          const SizedBox(height: 8),
          FilledButton.tonalIcon(
            onPressed: toggleSpeech,
            icon: Icon(listening ? Icons.stop : Icons.mic),
            label: Text(listening ? 'Stop listening' : 'Speak to text'),
          ),
          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed: saveDefect,
            icon: const Icon(Icons.save),
            label: const Text('Save Defect'),
          ),
        ],
      ),
    ),
  );
}

void showReportSheet(BuildContext context, Visit v) {
  final s = StoreProvider.of(context);
  final report = TextEditingController(text: v.report);
  final request = s.requests
      .where((item) => item.id == v.requestId)
      .firstOrNull;
  bool improvingReport = false;
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: _bg,
    builder: (sheetContext) => StatefulBuilder(
      builder: (sheetContext, setSheet) => Padding(
        padding: EdgeInsets.only(
          left: 18,
          right: 18,
          top: 18,
          bottom: MediaQuery.viewInsetsOf(sheetContext).bottom + 18,
        ),
        child: SizedBox(
          height: MediaQuery.sizeOf(sheetContext).height * .82,
          child: ListView(
            children: [
              const Text(
                'Visit report',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 8),
              Text(
                '${v.title} • ${v.location} • ${v.defects.length} defects',
                style: const TextStyle(color: _muted),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: report,
                minLines: 8,
                maxLines: 14,
                decoration: const InputDecoration(
                  labelText:
                      'Findings, photos summary, recommended actions, material needs',
                ),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: improvingReport || request == null
                      ? null
                      : () async {
                          setSheet(() => improvingReport = true);
                          final defectContext = v.defects.isEmpty
                              ? 'لا توجد عيوب مسجلة.'
                              : v.defects
                                    .map(
                                      (defect) =>
                                          '${defect.title} (${defect.severity}): ${defect.description}',
                                    )
                                    .join(' | ');
                          try {
                            report.text = await s.assistTaskWriting(
                              request,
                              fieldName:
                                  'تقرير المعاينة للزيارة ${v.title} في ${v.location}. العيوب المسجلة: $defectContext. يجب تنظيم النتائج، الأدلة، الإجراءات المقترحة، الخامات المطلوبة، والملاحظات التي تحتاج تأكيد',
                              currentText: report.text,
                            );
                          } catch (error) {
                            if (sheetContext.mounted) {
                              ScaffoldMessenger.of(sheetContext).showSnackBar(
                                SnackBar(content: Text(error.toString())),
                              );
                            }
                          } finally {
                            if (sheetContext.mounted) {
                              setSheet(() => improvingReport = false);
                            }
                          }
                        },
                  icon: improvingReport
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.auto_awesome),
                  label: Text(
                    report.text.trim().isEmpty
                        ? 'AI Fill Inspection Form'
                        : 'AI Improve Inspection Form',
                  ),
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () {
                  s.submitReport(v, report.text.trim());
                  Navigator.pop(sheetContext);
                },
                icon: const Icon(Icons.save),
                label: const Text('Submit report'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

void showProjectTaskSheet(BuildContext context, Project project) {
  final s = StoreProvider.of(context);
  final title = TextEditingController();
  final description = TextEditingController();
  final notes = TextEditingController();
  String? employeeId;
  Priority priority = Priority.medium;
  DateTime? dueDate;
  final attachments = <DefectEvidence>[];
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: _bg,
    builder: (sheetContext) => StatefulBuilder(
      builder: (sheetContext, setSheet) => Padding(
        padding: EdgeInsets.only(
          left: 18,
          right: 18,
          top: 18,
          bottom: MediaQuery.viewInsetsOf(sheetContext).bottom + 18,
        ),
        child: ListView(
          shrinkWrap: true,
          children: [
            const Text(
              'Create Project Task',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 6),
            Text(project.title, style: const TextStyle(color: _muted)),
            const SizedBox(height: 14),
            TextField(
              controller: title,
              decoration: const InputDecoration(labelText: 'Task title *'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: description,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(labelText: 'Description'),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String?>(
              initialValue: employeeId,
              decoration: const InputDecoration(
                labelText: 'Assign employee (optional)',
              ),
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('Unassigned'),
                ),
                ...s.employees.map(
                  (employee) => DropdownMenuItem<String?>(
                    value: employee.id,
                    child: Text('${employee.name} • ${employee.role}'),
                  ),
                ),
              ],
              onChanged: (value) => employeeId = value,
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<Priority>(
              initialValue: priority,
              decoration: const InputDecoration(labelText: 'Priority'),
              items: Priority.values
                  .map(
                    (value) => DropdownMenuItem(
                      value: value,
                      child: Text(enumLabel(value)),
                    ),
                  )
                  .toList(),
              onChanged: (value) {
                if (value != null) priority = value;
              },
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () async {
                final selected = await showDatePicker(
                  context: sheetContext,
                  initialDate:
                      dueDate ?? DateTime.now().add(const Duration(days: 2)),
                  firstDate: DateTime.now(),
                  lastDate: DateTime.now().add(const Duration(days: 3650)),
                );
                if (selected != null) setSheet(() => dueDate = selected);
              },
              icon: const Icon(Icons.event),
              label: Text(
                dueDate == null
                    ? 'Due date (optional)'
                    : 'Due ${DateFormat('MMM d, yyyy').format(dueDate!)}',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: notes,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(labelText: 'Notes'),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () async {
                final result = await FilePicker.pickFiles(allowMultiple: true);
                if (result == null || !sheetContext.mounted) return;
                setSheet(() {
                  attachments.addAll(
                    result.files.map(
                      (file) => DefectEvidence(
                        id: _uuid.v4(),
                        fileName: file.name,
                        type: evidenceTypeForFileName(file.name),
                        size: file.size,
                      ),
                    ),
                  );
                });
              },
              icon: const Icon(Icons.attach_file),
              label: const Text('Add Task Files'),
            ),
            ...attachments.map(
              (file) => ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.insert_drive_file),
                title: Text(file.fileName),
                trailing: IconButton(
                  onPressed: () => setSheet(() => attachments.remove(file)),
                  icon: const Icon(Icons.close),
                ),
              ),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: () {
                if (title.text.trim().isEmpty) return;
                final projectTasks = s.tasks
                    .where((task) => task.projectId == project.id)
                    .length;
                s.addProjectTask(
                  WorkTask(
                    id: _uuid.v4(),
                    title: title.text.trim(),
                    description: description.text.trim(),
                    clientId: project.clientId,
                    requestId: project.requestId,
                    visitId: project.visitId,
                    projectId: project.id,
                    assignedEmployeeId: employeeId,
                    priority: priority,
                    status: employeeId == null
                        ? TaskStatus.backlog
                        : TaskStatus.assigned,
                    dueAt: dueDate,
                    checklist: const [],
                    notes: notes.text.trim(),
                    order: projectTasks,
                    attachments: attachments,
                  ),
                );
                Navigator.pop(sheetContext);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Project task created.')),
                );
              },
              icon: const Icon(Icons.add_task),
              label: const Text('Create Task'),
            ),
          ],
        ),
      ),
    ),
  );
}

void showPurchaseInvoiceSheet(BuildContext context, Project project) {
  final s = StoreProvider.of(context);
  final vendor = TextEditingController();
  final description = TextEditingController();
  final amount = TextEditingController();
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: _bg,
    builder: (sheetContext) => Padding(
      padding: EdgeInsets.only(
        left: 18,
        right: 18,
        top: 18,
        bottom: MediaQuery.viewInsetsOf(sheetContext).bottom + 18,
      ),
      child: ListView(
        shrinkWrap: true,
        children: [
          const Text(
            'Add Purchase Invoice',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: vendor,
            decoration: const InputDecoration(labelText: 'Vendor *'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: description,
            decoration: const InputDecoration(labelText: 'Items / description'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Amount *'),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: () {
              final parsedAmount = double.tryParse(amount.text.trim());
              if (vendor.text.trim().isEmpty || parsedAmount == null) return;
              s.addPurchaseInvoice(
                PurchaseInvoice(
                  id: _uuid.v4(),
                  projectId: project.id,
                  vendor: vendor.text.trim(),
                  description: description.text.trim(),
                  status: 'Draft',
                  amount: parsedAmount,
                  createdAt: DateTime.now(),
                ),
              );
              Navigator.pop(sheetContext);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Purchase invoice added.')),
              );
            },
            icon: const Icon(Icons.save),
            label: const Text('Save Invoice'),
          ),
        ],
      ),
    ),
  );
}

void showAiSettings(BuildContext context) {
  final s = StoreProvider.of(context);
  final key = TextEditingController(text: s.openRouterKey);
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: _bg,
    builder: (_) => Padding(
      padding: EdgeInsets.only(
        left: 18,
        right: 18,
        top: 18,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 40,
      ),
      child: ListView(
        shrinkWrap: true,
        children: [
          const Text(
            'AI Settings',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 8),
          const Text(
            'For prototype only: key is saved locally in SharedPreferences. In production, never ship API keys in mobile apps; call AI through your backend.',
            style: TextStyle(color: _muted, height: 1.4),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: key,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'OpenRouter API Key'),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: () {
              s.setApiKey(key.text);
              Navigator.pop(context);
            },
            icon: const Icon(Icons.save),
            label: const Text('Save key locally'),
          ),
        ],
      ),
    ),
  );
}
