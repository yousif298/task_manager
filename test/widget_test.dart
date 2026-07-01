// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:untitled/main.dart';

void main() {
  test('creates ordered child tasks from request drafts', () async {
    SharedPreferences.setMockInitialValues({});
    final store = Store();
    await store.load();
    final request = store.requests.first;

    final count = store.createTasksFromDrafts(request, [
      TaskDraft(
        id: 'draft-2',
        requestId: request.id,
        title: 'Approval task',
        description: 'Second task',
        priority: Priority.high,
        needsApproval: true,
        order: 1,
      ),
      TaskDraft(
        id: 'draft-1',
        requestId: request.id,
        title: 'Site task',
        description: 'First task',
        priority: Priority.medium,
        needsVisit: true,
        order: 0,
        attachments: const [
          DefectEvidence(
            id: 'task-file',
            fileName: 'scope.pdf',
            type: EvidenceType.file,
            size: 1200,
          ),
        ],
      ),
    ]);

    final children =
        store.tasks
            .where(
              (task) =>
                  task.requestId == request.id &&
                  (task.title == 'Site task' || task.title == 'Approval task'),
            )
            .toList()
          ..sort((a, b) => a.order.compareTo(b.order));
    expect(count, 2);
    expect(children.map((task) => task.title), ['Site task', 'Approval task']);
    expect(children.first.assignedEmployeeId, isNull);
    expect(children.first.status, TaskStatus.backlog);
    expect(children.first.attachments.single.fileName, 'scope.pdf');
    expect(store.requests.first.status, RequestStatus.converted);
  });

  test('converts an approved inspection into a project', () async {
    SharedPreferences.setMockInitialValues({});
    final store = Store();
    await store.load();
    final visit = store.visits.first;
    store.submitReport(visit, 'Approved inspection findings');
    var updatedVisit = store.visits.first;
    store.setVisitReportApproval(updatedVisit, true);
    updatedVisit = store.visits.first;

    final project = store.convertVisitToProject(updatedVisit);
    final projectTasks = store.tasks
        .where((task) => task.projectId == project.id)
        .toList();

    expect(project.visitId, updatedVisit.id);
    expect(projectTasks, isNotEmpty);
    expect(store.projects, contains(project));

    store.addProjectTask(
      WorkTask(
        id: 'project-task',
        title: 'Assigned project task',
        description: '',
        clientId: project.clientId,
        requestId: project.requestId,
        visitId: project.visitId,
        projectId: project.id,
        assignedEmployeeId: store.employees.first.id,
        priority: Priority.high,
        status: TaskStatus.assigned,
        dueAt: null,
        checklist: const [],
      ),
    );
    store.addPurchaseInvoice(
      PurchaseInvoice(
        id: 'invoice-1',
        projectId: project.id,
        vendor: 'Test Vendor',
        description: 'Materials',
        status: 'Draft',
        amount: 1500,
        createdAt: DateTime.now(),
      ),
    );
    expect(
      store.tasks.where((task) => task.projectId == project.id).length,
      projectTasks.length + 1,
    );
    expect(store.purchaseInvoices.single.amount, 1500);
  });

  testWidgets('OpsFlow app loads its dashboard', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(1200, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const OpsFlowApp());
    await tester.pumpAndSettle();

    expect(find.text('OpsFlow AI'), findsOneWidget);
    expect(find.text('AI planning workspace'), findsOneWidget);
  });

  testWidgets('task card opens task details', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(1200, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const OpsFlowApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.view_kanban_outlined));
    await tester.pumpAndSettle();
    final taskCard = find.text('Draft quotation template');
    expect(taskCard, findsOneWidget);
    await tester.tap(taskCard);
    await tester.pumpAndSettle();

    expect(find.text('Task details'), findsOneWidget);
    expect(find.text('Checklist'), findsOneWidget);
  });

  testWidgets('projects navigation opens the projects screen', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(1200, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const OpsFlowApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.apartment_outlined));
    await tester.pumpAndSettle();

    expect(find.text('Projects'), findsWidgets);
    expect(find.text('No projects yet'), findsOneWidget);
  });
}
