import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:secureattend/core/routing/app_router.dart';
import 'package:secureattend/core/theme/app_theme.dart';
import 'package:secureattend/core/widgets/erp_shell.dart';
import 'package:secureattend/core/widgets/profile_edit_dialog.dart';
import 'package:secureattend/features/admin/presentation/widgets/admin_erp_views.dart';
import 'package:secureattend/features/session/presentation/widgets/faculty_students_view.dart';
import 'package:secureattend/main.dart';

void main() {
  testWidgets('App starts and shows login screen', (WidgetTester tester) async {
    await tester.pumpWidget(const ProviderScope(child: SecureAttendApp()));
    await tester.pumpAndSettle(const Duration(seconds: 3));
    // App should render without crashing
    expect(find.byType(MaterialApp), findsOneWidget);
  });

  testWidgets('ErpResponsiveDataTable fills wide container without trailing gap',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ErpResponsiveDataTable(
            minWidth: 780,
            columns: [
              DataColumn(label: Text('Code')),
              DataColumn(label: Text('Course Title')),
              DataColumn(label: Text('Faculty')),
              DataColumn(label: Text('Actions')),
            ],
            rows: [
              DataRow(
                cells: [
                  DataCell(Text('KCS-602')),
                  DataCell(Text('Web Development')),
                  DataCell(Text('Faculty Instructor')),
                  DataCell(Icon(Icons.edit_outlined)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    final tableSize = tester.getSize(find.byType(Table));
    expect(tableSize.width, equals(1200.0));
    final lastIconRect = tester.getRect(find.byIcon(Icons.edit_outlined));
    expect(lastIconRect.right, greaterThan(1100.0));
  });

  testWidgets('ErpToolbarSearch vertically aligns placeholder with ErpToolbarSelect',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ErpFilterToolbar(
            searchField: ErpToolbarSearch(
              value: '',
              hintText: 'Search name, email...',
              onChanged: (_) {},
            ),
            filters: [
              ErpToolbarSelect<String?>(
                prefix: 'Branch',
                value: null,
                options: const [
                  ErpToolbarOption<String?>(value: null, label: 'All Branches'),
                ],
                onChanged: (_) {},
              ),
            ],
            actions: [
              ErpSquareIconButton(
                icon: Icons.refresh_rounded,
                tooltip: 'Refresh',
                onPressed: () {},
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    final hintCenterY = tester.getCenter(find.text('Search name, email...')).dy;
    final selectCenterY = tester.getCenter(find.text('All Branches')).dy;
    expect((hintCenterY - selectCenterY).abs(), lessThanOrEqualTo(1.5));
    final toolbarRight = tester.getRect(find.byType(ErpFilterToolbar)).right;
    final actionRight = tester.getRect(find.byType(ErpSquareIconButton)).right;
    expect(toolbarRight - actionRight, lessThanOrEqualTo(16.0));
  });

  testWidgets('Faculty My Courses Actions buttons sit side-by-side without overlap',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1000, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ErpResponsiveDataTable(
            minWidth: 940,
            columns: const [
              DataColumn(label: Text('Code')),
              DataColumn(label: Text('Course Name')),
              DataColumn(label: Text('Branch / Sem')),
              DataColumn(label: Text('Enrolled')),
              DataColumn(label: Text('Actions')),
            ],
            rows: [
              DataRow(
                cells: [
                  const DataCell(Text('100')),
                  const DataCell(Text('ADA')),
                  const DataCell(Text('CSE • Sem 5')),
                  const DataCell(ErpStatusPill(text: '5 students', color: AppTheme.kietNavy)),
                  DataCell(
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          height: 34,
                          child: OutlinedButton.icon(
                            onPressed: () {},
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 12),
                              minimumSize: const Size(0, 34),
                            ),
                            icon: const Icon(Icons.grid_on_rounded, size: 14),
                            label: const Text('Attendance Register', style: TextStyle(fontSize: 12)),
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          height: 34,
                          child: ElevatedButton.icon(
                            onPressed: () {},
                            style: ElevatedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 12),
                              minimumSize: const Size(0, 34),
                            ),
                            icon: const Icon(Icons.play_arrow_rounded, size: 16),
                            label: const Text('Start Lecture', style: TextStyle(fontSize: 12)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    final regRect = tester.getRect(find.text('Attendance Register'));
    final startRect = tester.getRect(find.text('Start Lecture'));
    expect((regRect.center.dy - startRect.center.dy).abs(), lessThanOrEqualTo(1.0));
    expect(startRect.left, greaterThan(regRect.right + 16.0));
  });

  testWidgets('AdminSessionsView and FacultyStudentsView tables fill 1440px width',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AdminSessionsView(
            sessions: const [
              {
                'courseCode': '100',
                'courseName': 'ADA',
                'startedAt': '2026-12-24T17:17:00Z',
                'attendanceCount': 0,
                'status': 'ACTIVE',
              },
            ],
            onRefresh: () {},
          ),
        ),
      ),
    );
    await tester.pump();
    // 1440 - 48 (24px padding on left & right) - 2 (Container 1px border each side) = 1390
    expect(tester.getSize(find.byType(Table)).width, greaterThanOrEqualTo(1388.0));
    expect(tester.getRect(find.text('ACTIVE')).right, greaterThan(1250.0));

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FacultyStudentsView(
            students: const [
              {
                'id': 's1',
                'fullName': 'Sample Student',
                'email': 'student@secureattend.com',
                'rollNo': '2200290100001',
                'branch': 'CSE',
                'semester': 6,
                'section': 'A',
                'faceEnrolled': false,
                'deviceRegistered': false,
                'assignedCourses': [
                  {'courseId': 'c1', 'courseCode': '100', 'courseName': 'ADA'}
                ],
              },
            ],
            courses: const [
              {'id': 'c1', 'code': '100', 'name': 'ADA'}
            ],
            loading: false,
            onRefresh: () {},
            onInspectStudent: (_) {},
            onRemoveDevice: (_) {},
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.getSize(find.byType(Table)).width, greaterThanOrEqualTo(1388.0));
    expect(tester.getRect(find.byIcon(Icons.chevron_right_rounded)).right, greaterThan(1250.0));
  });

  testWidgets('Router maps root and roles to clean path URLs without hash fragments',
      (WidgetTester tester) async {
    expect(defaultHomeForRole('ADMIN'), '/admin');
    expect(defaultHomeForRole('FACULTY'), '/faculty/sessions');
    expect(defaultHomeForRole('STUDENT'), '/student/scan');
    expect(defaultHomeForRole(null), '/login');

    final container = ProviderContainer();
    addTearDown(container.dispose);
    final router = container.read(appRouterProvider);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    router.go('/admin');
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/login');
    expect(router.routeInformationProvider.value.uri.fragment, isEmpty);
  });

  testWidgets('Admin Faculty and Students tables do not scroll horizontally on desktop width',
      (WidgetTester tester) async {
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    for (final spec in [
      (role: 'FACULTY', width: 1050.0),
      (role: 'STUDENT', width: 1300.0),
    ]) {
      tester.view.physicalSize = Size(spec.width, 800);
      tester.view.devicePixelRatio = 1.0;
      final role = spec.role;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AdminDirectoryView(
              role: role,
              users: [
                {
                  'id': 'u1',
                  'role': role,
                  'rollNo': '2200290100001',
                  'fullName': 'Sample Student',
                  'email': 'student@secureattend.com',
                  'username': 'samplestudent',
                  'branch': 'CSE',
                  'semester': 6,
                  'section': 'A',
                  'faceEnrolled': false,
                  'deviceRegistered': false,
                  'status': 'ACTIVE',
                },
              ],
              courses: const [],
              currentUserId: null,
              loading: false,
              searchController: TextEditingController(),
              searchQuery: '',
              branchFilter: null,
              statusFilter: 'ALL',
              branches: const ['CSE'],
              onSearchChanged: (_) {},
              onBranchChanged: (_) {},
              onStatusChanged: (_) {},
              onRefresh: () {},
              onDownloadTemplate: () {},
              onImportExcel: () {},
              onCreateUser: () {},
              onEdit: (_) {},
              onResetPassword: (_) {},
              onResetDevice: (_) {},
              onToggleStatus: (_) {},
              onDelete: (_) {},
            ),
          ),
        ),
      );
      await tester.pump();

      final scrollableState = tester.state<ScrollableState>(
        find.descendant(
          of: find.byType(ErpResponsiveDataTable),
          matching: find.byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.right,
          ),
        ),
      );
      expect(scrollableState.position.maxScrollExtent, equals(0.0));
      expect(
        tester.getRect(find.byIcon(Icons.more_vert_rounded)).right,
        lessThanOrEqualTo(spec.width - 24.0),
      );
    }
  });

  testWidgets('ErpUserAvatar and ErpProfileChangeRequestsCard render initials, photo bytes, and diff',
      (WidgetTester tester) async {
    final tinyPng = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                ErpUserAvatar(
                  fullName: 'Test Admin',
                  overrideBytes: tinyPng,
                  radius: 20,
                ),
                ErpProfileChangeRequestsCard(
                  title: 'Pending Profile Change Requests',
                  requests: const [
                    {
                      'id': 'req-1',
                      'userId': 'user-1',
                      'userFullName': 'Rijul Jain',
                      'userEmail': 'rijuljain75@gmail.com',
                      'targetRole': 'STUDENT',
                      'hasPhotoChange': true,
                      'removePhoto': false,
                      'changes': [
                        {
                          'field': 'profilePhoto',
                          'label': 'Profile Photo',
                          'currentValue': 'Initials',
                          'requestedValue': 'New photo',
                        },
                      ],
                    },
                  ],
                  onApprove: (_) {},
                  onReject: (_) {},
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(Image), findsOneWidget);
    expect(find.text('Rijul Jain'), findsOneWidget);
    expect(find.byType(ErpUserAvatar), findsNWidgets(4));
    expect(find.byIcon(Icons.arrow_forward_rounded), findsOneWidget);
  });
}
