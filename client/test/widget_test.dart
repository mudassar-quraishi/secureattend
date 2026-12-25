import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:secureattend/core/routing/app_router.dart';
import 'package:secureattend/core/theme/app_theme.dart';
import 'package:secureattend/core/widgets/erp_shell.dart';
import 'package:secureattend/core/widgets/profile_edit_dialog.dart';
import 'package:secureattend/features/admin/presentation/admin_dashboard_screen.dart';
import 'package:secureattend/features/admin/presentation/widgets/admin_erp_views.dart';
import 'package:secureattend/features/admin/presentation/widgets/admin_form_dialogs.dart';
import 'package:secureattend/features/auth/presentation/forgot_password_screen.dart';
import 'package:secureattend/features/auth/presentation/login_screen.dart';
import 'package:secureattend/features/auth/presentation/register_screen.dart';
import 'package:secureattend/features/auth/presentation/reset_password_screen.dart';
import 'package:secureattend/features/scan/presentation/widgets/student_location_card.dart';
import 'package:secureattend/features/session/presentation/widgets/edit_session_settings_dialog.dart';
import 'package:secureattend/features/session/presentation/widgets/faculty_students_view.dart';
import 'package:secureattend/main.dart';

void main() {
  testWidgets('App starts and shows login screen', (WidgetTester tester) async {
    await tester.pumpWidget(const ProviderScope(child: SecureAttendApp()));
    await tester.pumpAndSettle(const Duration(seconds: 3));
    // App should render without crashing
    expect(find.byType(MaterialApp), findsOneWidget);
  });

  testWidgets('LoginScreen submits form when pressing Enter in password field',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: LoginScreen()),
      ),
    );
    await tester.pumpAndSettle();

    final fields = find.byType(TextFormField);
    expect(fields, findsNWidgets(2));

    // Submitting via Enter on empty fields should trigger validation just like tapping Sign In
    await tester.enterText(fields.at(0), 'student@kiet.edu');
    await tester.showKeyboard(fields.at(1));
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();

    expect(find.text('Password is required'), findsOneWidget);
    expect(find.text('Forgot Password?'), findsOneWidget);
  });

  testWidgets('ForgotPasswordScreen and ResetPasswordScreen validate inputs cleanly',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: ForgotPasswordScreen()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.showKeyboard(find.byType(TextFormField));
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(find.text('Email address is required'), findsOneWidget);

    // Missing token shows clear error + request-new-link CTA
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: ResetPasswordScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Request New Reset Link'), findsOneWidget);

    // Valid token renders password fields and validates mismatch
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: ResetPasswordScreen(token: 'sample-token')),
      ),
    );
    await tester.pumpAndSettle();
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'NewPass123!');
    await tester.enterText(fields.at(1), 'DifferentPass123!');
    await tester.tap(find.text('Update Password'));
    await tester.pump();
    expect(find.text('Passwords do not match'), findsOneWidget);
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
                  'employeeId': 'EMP-1001',
                  'fullName': 'Sample Student',
                  'email': 'student@secureattend.com',
                  'username': 'samplestudent',
                  'branch': 'CSE',
                  'year': 3,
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

  testWidgets('AdminApprovalsView shows only Name and Role and opens role-adaptive detail modal',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final pendingUsers = <Map<String, dynamic>>[
      {
        'id': 'f1',
        'fullName': 'Saurabh Chaudhary',
        'username': 'saurabh_c',
        'email': 'saurabh@kiet.edu',
        'role': 'FACULTY',
        'status': 'PENDING',
        'branch': 'MCA',
        'employeeId': 'EMP-4096',
        'createdAt': '2026-12-25T10:30:00Z',
      },
      {
        'id': 's1',
        'fullName': 'Aarav Verma',
        'username': 'aarav_v',
        'email': 'aarav@kiet.edu',
        'role': 'STUDENT',
        'status': 'PENDING',
        'branch': 'CSE',
        'rollNo': '2200290100099',
        'fatherName': 'Rajesh Verma',
        'year': 3,
        'semester': 6,
        'section': 'A',
        'createdAt': '2026-12-25T11:00:00Z',
      },
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AdminApprovalsView(
            pendingUsers: pendingUsers,
            pendingProfileChanges: const [],
            adminUsers: const [],
            currentUserId: null,
            onApprove: (_) {},
            onReject: (_) {},
            onApproveProfileChange: (_) {},
            onRejectProfileChange: (_) {},
            onCreateAdmin: () {},
            onEditAdmin: (_) {},
            onResetPassword: (_) {},
          ),
        ),
      ),
    );
    await tester.pump();

    // Main list displays ONLY Name and Role — no email, branch, roll number, or employee ID
    expect(find.text('Saurabh Chaudhary'), findsOneWidget);
    expect(find.text('FACULTY'), findsOneWidget);
    expect(find.text('Aarav Verma'), findsOneWidget);
    expect(find.text('STUDENT'), findsOneWidget);
    expect(find.textContaining('saurabh@kiet.edu'), findsNothing);
    expect(find.textContaining('EMP-4096'), findsNothing);
    expect(find.textContaining('MCA'), findsNothing);
    expect(find.textContaining('aarav@kiet.edu'), findsNothing);
    expect(find.textContaining('2200290100099'), findsNothing);
    expect(find.textContaining('Rajesh Verma'), findsNothing);

    // Clicking Faculty name opens modal with Employee ID and without Roll No / Father's Name
    await tester.tap(find.text('Saurabh Chaudhary'));
    await tester.pumpAndSettle();
    expect(find.byType(UserRegistrationDetailDialog), findsOneWidget);
    expect(find.text('EMPLOYEE ID (COLLEGE ASSIGNED)'), findsOneWidget);
    expect(find.text('EMP-4096'), findsOneWidget);
    expect(find.text('saurabh@kiet.edu'), findsOneWidget);
    expect(find.text('MCA'), findsOneWidget);
    expect(find.text('University Roll No'), findsNothing);
    expect(find.text("Father's Name"), findsNothing);

    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    // Clicking Student name opens modal with Roll No, Father's Name & Year and without Employee ID
    await tester.tap(find.text('Aarav Verma'));
    await tester.pumpAndSettle();
    expect(find.byType(UserRegistrationDetailDialog), findsOneWidget);
    expect(find.text('University Roll No'), findsOneWidget);
    expect(find.text('2200290100099'), findsOneWidget);
    expect(find.text("Father's Name"), findsOneWidget);
    expect(find.text('Rajesh Verma'), findsOneWidget);
    expect(find.text('Year'), findsOneWidget);
    expect(find.text('Year 3'), findsOneWidget);
    expect(find.text('EMPLOYEE ID (COLLEGE ASSIGNED)'), findsNothing);
  });

  testWidgets('RegisterScreen dynamically adapts fields for Student and Faculty roles',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: RegisterScreen()),
      ),
    );
    await tester.pumpAndSettle();

    // Default Student fields visible (including Year)
    expect(find.text("Father's Name *"), findsOneWidget);
    expect(find.text('University Roll No *'), findsOneWidget);
    expect(find.text('Year *'), findsOneWidget);
    expect(find.text('Employee ID *'), findsNothing);

    // Switch to Faculty registration
    await tester.tap(find.text('Faculty Registration'));
    await tester.pumpAndSettle();

    expect(find.text('Employee ID *'), findsOneWidget);
    expect(find.text("Father's Name *"), findsNothing);
    expect(find.text('University Roll No *'), findsNothing);
    expect(find.text('Year *'), findsNothing);
    expect(find.text('Sem *'), findsNothing);
    expect(find.text('Sec *'), findsNothing);
  });

  testWidgets('AdminUserFormDialog shows Year field for Student and hides it for Faculty',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: AdminUserFormDialog(
              key: const ValueKey('dlg_student'),
              initialRole: 'STUDENT',
              branches: const ['CSE', 'MCA'],
              onSaved: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Year *'), findsOneWidget);
    expect(find.text('Semester *'), findsOneWidget);
    expect(find.text('Section *'), findsOneWidget);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: AdminUserFormDialog(
              key: const ValueKey('dlg_faculty'),
              initialRole: 'FACULTY',
              branches: const ['CSE', 'MCA'],
              onSaved: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Employee ID *'), findsOneWidget);
    expect(find.text('Year *'), findsNothing);
    expect(find.text('Semester *'), findsNothing);
    expect(find.text('Section *'), findsNothing);
  });

  test('filterEligibleStudentsForCourse matches branch, year, semester, and section strictly', () {
    final course = {
      'branch': 'MCA',
      'year': 2,
      'semester': 3,
      'section': 'C',
    };
    final users = <Map<String, dynamic>>[
      {'id': 'match', 'role': 'STUDENT', 'status': 'ACTIVE', 'branch': 'mca', 'year': 2, 'semester': 3, 'section': 'c'},
      {'id': 'wrong_year', 'role': 'STUDENT', 'status': 'ACTIVE', 'branch': 'MCA', 'year': 1, 'semester': 3, 'section': 'C'},
      {'id': 'wrong_sem', 'role': 'STUDENT', 'status': 'ACTIVE', 'branch': 'MCA', 'year': 2, 'semester': 4, 'section': 'C'},
      {'id': 'wrong_section', 'role': 'STUDENT', 'status': 'ACTIVE', 'branch': 'MCA', 'year': 2, 'semester': 3, 'section': 'D'},
      {'id': 'wrong_branch', 'role': 'STUDENT', 'status': 'ACTIVE', 'branch': 'CSE', 'year': 2, 'semester': 3, 'section': 'C'},
      {'id': 'inactive', 'role': 'STUDENT', 'status': 'DEACTIVATED', 'branch': 'MCA', 'year': 2, 'semester': 3, 'section': 'C'},
      {'id': 'missing_section', 'role': 'STUDENT', 'status': 'ACTIVE', 'branch': 'MCA', 'year': 2, 'semester': 3},
    ];

    final eligible = filterEligibleStudentsForCourse(users, course);
    expect(eligible.map((u) => u['id']).toList(), ['match']);
    expect(filterEligibleStudentsForCourse(users, {'branch': 'MCA', 'year': 2, 'section': 'C'}), isEmpty);
    expect(filterEligibleStudentsForCourse(users, {'branch': 'MCA', 'semester': 3, 'section': 'C'}), isEmpty);
    expect(filterEligibleStudentsForCourse(users, {'branch': 'MCA', 'year': 2, 'semester': 3}), isEmpty);
  });

  testWidgets('AdminCourseFormDialog includes Section dropdown',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: AdminCourseFormDialog(
              facultyUsers: const [],
              branches: const ['CSE', 'MCA'],
              onSaved: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Section *'), findsOneWidget);
  });

  testWidgets('AdminDirectoryView filters Students by Year and Semester',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final students = <Map<String, dynamic>>[
      {
        'id': 's1',
        'role': 'STUDENT',
        'status': 'ACTIVE',
        'fullName': 'Rijul Jain',
        'email': 'rijul@kiet.edu',
        'rollNo': '2200290100002',
        'branch': 'MCA',
        'year': 2,
        'semester': 3,
        'section': 'C',
      },
      {
        'id': 's2',
        'role': 'STUDENT',
        'status': 'ACTIVE',
        'fullName': 'MCA First Year',
        'email': 'mcast1@kiet.edu',
        'rollNo': '202510116100780',
        'branch': 'MCA',
        'year': 1,
        'semester': 1,
        'section': 'D',
      },
    ];

    int? selectedYear = 2;
    int? selectedSemester;
    final ctrl = TextEditingController();
    addTearDown(ctrl.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AdminDirectoryView(
            role: 'STUDENT',
            users: students,
            courses: const [],
            currentUserId: null,
            loading: false,
            searchController: ctrl,
            searchQuery: '',
            branchFilter: 'MCA',
            yearFilter: selectedYear,
            semesterFilter: selectedSemester,
            statusFilter: 'ALL',
            branches: const ['MCA'],
            onSearchChanged: (_) {},
            onBranchChanged: (_) {},
            onYearChanged: (v) => selectedYear = v,
            onSemesterChanged: (v) => selectedSemester = v,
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

    expect(find.text('Rijul Jain'), findsOneWidget);
    expect(find.text('MCA First Year'), findsNothing);
    expect(find.text('1 student'), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AdminDirectoryView(
            key: const ValueKey('dir_sem1'),
            role: 'STUDENT',
            users: students,
            courses: const [],
            currentUserId: null,
            loading: false,
            searchController: ctrl,
            searchQuery: '',
            branchFilter: 'MCA',
            yearFilter: null,
            semesterFilter: 1,
            statusFilter: 'ALL',
            branches: const ['MCA'],
            onSearchChanged: (_) {},
            onBranchChanged: (_) {},
            onYearChanged: (_) {},
            onSemesterChanged: (_) {},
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

    expect(find.text('Rijul Jain'), findsNothing);
    expect(find.text('MCA First Year'), findsOneWidget);
    expect(find.text('1 student'), findsOneWidget);
  });

  testWidgets('StudentLocationCard displays coordinates, button, and geofence status',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StudentLocationCard(
            latitude: 28.752000,
            longitude: 77.498700,
            accuracyMeters: 12.5,
            fetchedAt: DateTime(2026, 12, 25, 19, 30, 0),
            isFetching: false,
            errorMessage: null,
            activeSessions: const [
              {
                'sessionId': 'sess-in',
                'courseCode': 'KCS-602',
                'courseName': 'ML',
                'geofenceRadiusMeters': 100,
              },
              {
                'sessionId': 'sess-out',
                'courseCode': 'KCS-801',
                'courseName': 'Major Project',
                'geofenceRadiusMeters': 50,
              },
            ],
            geofenceChecks: const {
              'sess-in': {
                'withinGeofence': true,
                'distanceMeters': 18.4,
                'radiusMeters': 100,
              },
              'sess-out': {
                'withinGeofence': false,
                'distanceMeters': 125.7,
                'radiusMeters': 50,
              },
            },
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Fetch Current Location'), findsNothing);
    expect(find.text('AUTO • 5s'), findsOneWidget);
    expect(find.text('28.752000'), findsOneWidget);
    expect(find.text('77.498700'), findsOneWidget);
    expect(find.text('WITHIN GEOFENCE'), findsOneWidget);
    expect(find.text('OUTSIDE GEOFENCE'), findsOneWidget);
    expect(find.textContaining('Inside classroom area'), findsOneWidget);
    expect(find.textContaining('Outside classroom area'), findsOneWidget);
    expect(find.textContaining('m away'), findsNothing);
    expect(find.textContaining('limit:'), findsNothing);
  });

  testWidgets('EditSessionSettingsDialog pre-populates fields and validates bounds',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: EditSessionSettingsDialog(
              sessionId: 'sess-1',
              courseLabel: 'KCS-602 — ML',
              initialLat: 28.752,
              initialLon: 77.4987,
              initialRadiusMeters: 80,
              initialRotationSeconds: 15,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Edit Active Session Settings'), findsOneWidget);
    expect(find.text('28.752000'), findsOneWidget);
    expect(find.text('77.498700'), findsOneWidget);
    expect(find.text('80'), findsOneWidget);
    expect(find.text('15'), findsOneWidget);

    // Invalid rotation time triggers inline validation
    await tester.enterText(find.widgetWithText(TextFormField, 'QR Rotation Time *'), '2');
    await tester.tap(find.text('Save Settings'));
    await tester.pump();
    expect(find.text('Enter 5–60 seconds'), findsOneWidget);
  });

  testWidgets('Key pages and modals render cleanly without overflow across 320/375/390/414px mobile widths',
      (WidgetTester tester) async {
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final sampleCourses = <Map<String, dynamic>>[
      {
        'id': 'c1',
        'code': 'KCS-602',
        'name': 'Machine Learning',
        'branch': 'MCA',
        'year': 2,
        'semester': 3,
        'section': 'C',
        'facultyId': 'f1',
        'facultyName': 'Saurabh Chaudhary',
        'enrolledCount': 1,
        'courseType': 'CORE',
        'credits': 4,
        'isActive': true,
      },
    ];
    final sampleUsers = <Map<String, dynamic>>[
      {
        'id': 's1',
        'role': 'STUDENT',
        'status': 'ACTIVE',
        'fullName': 'Rijul Jain',
        'email': 'rbj@kiet.edu',
        'username': 'rijul',
        'rollNo': '202510116100179',
        'fatherName': 'Father Name',
        'branch': 'MCA',
        'year': 2,
        'semester': 3,
        'section': 'C',
        'faceEnrolled': true,
        'deviceRegistered': true,
        'activeDevice': {'deviceLabel': 'Pixel 8', 'platform': 'android', 'maskedFingerprint': 'ab12••••ef90'},
        'assignedCourses': [
          {'courseId': 'c1', 'courseCode': 'KCS-602', 'courseName': 'Machine Learning'},
        ],
      },
      {
        'id': 'f1',
        'role': 'FACULTY',
        'status': 'ACTIVE',
        'fullName': 'Saurabh Chaudhary',
        'email': 'sc@kiet.edu',
        'branch': 'MCA',
        'employeeId': 'EMP-4096',
      },
    ];
    final sampleSessions = <Map<String, dynamic>>[
      {
        'id': 'sess-1',
        'courseCode': 'KCS-602',
        'courseName': 'Machine Learning',
        'status': 'ACTIVE',
        'startedAt': '2026-12-25T10:00:00Z',
        'attendanceCount': 1,
      },
    ];
    final sampleShortages = <Map<String, dynamic>>[
      {
        'rollNo': '202510116100179',
        'studentName': 'Rijul Jain',
        'studentEmail': 'rbj@kiet.edu',
        'branch': 'MCA',
        'courseCode': 'KCS-602',
        'courseName': 'Machine Learning',
        'attendedCount': 1,
        'totalSessions': 4,
        'attendancePercentage': 25.0,
      },
    ];
    final sampleStats = <String, dynamic>{
      'activeCourses': 1,
      'totalStudents': 1,
      'totalFaculty': 1,
      'activeSessions': 1,
      'pendingReviews': 0,
      'weeklyTrend': [
        {'date': '2026-12-19', 'present': 1, 'flagged': 0, 'rejected': 0},
        {'date': '2026-12-20', 'present': 2, 'flagged': 1, 'rejected': 0},
        {'date': '2026-12-21', 'present': 0, 'flagged': 0, 'rejected': 0},
        {'date': '2026-12-22', 'present': 3, 'flagged': 0, 'rejected': 1},
        {'date': '2026-12-23', 'present': 1, 'flagged': 0, 'rejected': 0},
        {'date': '2026-12-24', 'present': 0, 'flagged': 0, 'rejected': 0},
        {'date': '2026-12-25', 'present': 1, 'flagged': 0, 'rejected': 0},
      ],
    };

    final searchCtrl = TextEditingController();
    addTearDown(searchCtrl.dispose);

    for (final width in [320.0, 375.0, 390.0, 414.0]) {
      tester.view.physicalSize = Size(width, 812);
      tester.view.devicePixelRatio = 1.0;

      final cases = <(String name, Widget widget)>[
        ('LoginScreen', const ProviderScope(child: MaterialApp(home: LoginScreen()))),
        ('RegisterScreen', const ProviderScope(child: MaterialApp(home: RegisterScreen()))),
        (
          'StudentShellBottomNav',
          ProviderScope(
            child: MaterialApp(
              home: ErpShell(
                portalTitle: 'Student Portal',
                pageTitle: 'Dashboard',
                navItems: const [
                  ErpNavItem(id: 'dashboard', label: 'Academic Dashboard', shortLabel: 'Dashboard', icon: Icons.dashboard_outlined),
                  ErpNavItem(id: 'scan', label: 'Mark Attendance', shortLabel: 'Scan', icon: Icons.qr_code_scanner_rounded),
                  ErpNavItem(id: 'setup', label: 'Biometric & Device ID', shortLabel: 'Setup', icon: Icons.verified_user_outlined),
                ],
                selectedNavId: 'dashboard',
                onNavSelected: (_) {},
                mobileHeaderActions: [
                  IconButton(onPressed: () {}, icon: const Icon(Icons.qr_code_scanner_rounded)),
                  IconButton(onPressed: () {}, icon: const Icon(Icons.refresh_rounded)),
                ],
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(12),
                  child: StudentLocationCard(
                    latitude: 28.752,
                    longitude: 77.4987,
                    accuracyMeters: 10,
                    fetchedAt: DateTime(2026, 12, 25, 19, 30),
                    isFetching: false,
                    errorMessage: null,
                    activeSessions: const [
                      {'sessionId': 'sess-1', 'courseCode': 'KCS-602', 'courseName': 'ML', 'geofenceRadiusMeters': 100},
                    ],
                    geofenceChecks: const {
                      'sess-1': {'withinGeofence': true, 'distanceMeters': 15.2, 'radiusMeters': 100},
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
        (
          'AdminOverviewView',
          MaterialApp(
            home: Scaffold(
              body: AdminOverviewView(
                courses: sampleCourses,
                users: sampleUsers,
                pendingUsers: const [],
                sessions: sampleSessions,
                stats: sampleStats,
                onNavigate: (_) {},
                onApproveUser: (_) {},
                onRejectUser: (_) {},
              ),
            ),
          ),
        ),
        (
          'AdminCoursesView',
          MaterialApp(
            home: Scaffold(
              body: AdminCoursesView(
                courses: sampleCourses,
                loading: false,
                search: '',
                branchFilter: null,
                branches: const ['MCA'],
                onSearchChanged: (_) {},
                onBranchChanged: (_) {},
                onCreateCourse: () {},
                onRefresh: () {},
                onEnroll: (_) {},
                onMatrix: (_) {},
                onEdit: (_) {},
                onDelete: (_) {},
              ),
            ),
          ),
        ),
        (
          'AdminDirectoryView-Student',
          MaterialApp(
            home: Scaffold(
              body: AdminDirectoryView(
                role: 'STUDENT',
                users: sampleUsers,
                courses: sampleCourses,
                currentUserId: null,
                loading: false,
                searchController: searchCtrl,
                searchQuery: '',
                branchFilter: null,
                yearFilter: null,
                semesterFilter: null,
                statusFilter: 'ALL',
                branches: const ['MCA'],
                onSearchChanged: (_) {},
                onBranchChanged: (_) {},
                onYearChanged: (_) {},
                onSemesterChanged: (_) {},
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
        ),
        (
          'AdminApprovalsView',
          MaterialApp(
            home: Scaffold(
              body: AdminApprovalsView(
                pendingUsers: [sampleUsers.last],
                pendingProfileChanges: const [],
                adminUsers: const [
                  {'id': 'a1', 'fullName': 'System Admin', 'email': 'admin@secureattend.com'},
                ],
                currentUserId: 'a1',
                onApprove: (_) {},
                onReject: (_) {},
                onApproveProfileChange: (_) {},
                onRejectProfileChange: (_) {},
                onCreateAdmin: () {},
                onEditAdmin: (_) {},
                onResetPassword: (_) {},
              ),
            ),
          ),
        ),
        (
          'AdminSessionsView',
          MaterialApp(
            home: Scaffold(
              body: AdminSessionsView(sessions: sampleSessions, onRefresh: () {}),
            ),
          ),
        ),
        (
          'AdminShortagesView',
          MaterialApp(
            home: Scaffold(
              body: AdminShortagesView(
                shortages: sampleShortages,
                threshold: 75.0,
                branchFilter: null,
                branches: const ['MCA'],
                onThresholdChanged: (_) {},
                onBranchChanged: (_) {},
                onExportExcel: () {},
              ),
            ),
          ),
        ),
        (
          'FacultyStudentsView',
          MaterialApp(
            home: Scaffold(
              body: FacultyStudentsView(
                students: [sampleUsers.first],
                courses: sampleCourses,
                loading: false,
                onRefresh: () {},
                onInspectStudent: (_) {},
                onRemoveDevice: (_) {},
              ),
            ),
          ),
        ),
        (
          'FacultyBoundDevicesView',
          MaterialApp(
            home: Scaffold(
              body: FacultyBoundDevicesView(
                students: [sampleUsers.first],
                loading: false,
                onRefresh: () {},
                onInspectStudent: (_) {},
                onRemoveDevice: (_) {},
              ),
            ),
          ),
        ),
        (
          'EditSessionSettingsDialog',
          const ProviderScope(
            child: MaterialApp(
              home: Scaffold(
                body: EditSessionSettingsDialog(
                  sessionId: 'sess-1',
                  courseLabel: 'KCS-602 — Machine Learning',
                  initialLat: 28.752,
                  initialLon: 77.4987,
                  initialRadiusMeters: 80,
                  initialRotationSeconds: 15,
                ),
              ),
            ),
          ),
        ),
        (
          'UserRegistrationDetailDialog',
          MaterialApp(
            home: Scaffold(
              body: UserRegistrationDetailDialog(
                user: sampleUsers.first,
              ),
            ),
          ),
        ),
      ];

      final failures = <String>[];
      for (final c in cases) {
        await tester.pumpWidget(KeyedSubtree(key: ValueKey('${c.$1}_$width'), child: c.$2));
        await tester.pumpAndSettle();
        final err = tester.takeException();
        if (err != null) {
          failures.add('${c.$1} @ ${width}px: $err');
        }
      }
      expect(failures, isEmpty, reason: failures.join('\n'));
    }
  });
}
