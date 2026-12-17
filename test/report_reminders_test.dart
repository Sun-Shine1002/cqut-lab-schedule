import 'package:cqut_lab_schedule/models/course.dart';
import 'package:cqut_lab_schedule/models/term_calendar.dart';
import 'package:cqut_lab_schedule/services/report_reminders.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('旧版截图中的八个物理实验均可识别', () {
    for (final name in [
      '测量误差与实验数据处理',
      '迈克尔逊干涉仪的调整与使用',
      '电压补偿在伏安法测电阻中的应用',
      '虚拟实验-单摆测量重力加速度',
      '用牛顿环法测球面的曲率半径',
      '液体表面张力系数的测定',
      '变温霍耳效应及其参数测定',
      '数字示波器的使用',
    ]) {
      final course = Course(
        name: name,
        week: 4,
        weekday: 4,
        startTime: '13:50',
        endTime: '16:05',
        location: '',
        teacher: '',
      );
      expect(isPhysicsLab(course), isTrue, reason: name);
    }
  });

  testWidgets('仅主动开启后安排物理实验，自动识别旧课表并排除数电', (tester) async {
    const channel = MethodChannel('cqut/report_reminders');
    final calls = <MethodCall>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'status') {
        return {'seen': false, 'enabled': false};
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    Course lab(String name, bool? physics) => Course(
      name: name,
      physicsLab: physics,
      week: 1,
      weekday: 2,
      startTime: '10:30',
      endTime: '12:45',
      location: '',
      teacher: '',
    );
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: Text('课表'))),
    );
    final result = ReportReminders.configure(
      tester.element(find.text('课表')),
      TermCalendar(DateTime.utc(2026, 12, 28)),
      [
        lab('牛顿环', true),
        lab('物理实验', false),
        lab('数电 · 数字示波器的使用', null),
        lab('光栅衍射', null),
      ],
      startup: true,
    );
    await tester.pumpAndSettle();
    expect(calls.map((call) => call.method), ['status']);
    expect(find.text('数电'), findsNothing);
    expect(find.byType(CheckboxListTile), findsNothing);
    expect(find.text('已识别到 2 次物理实验。'), findsOneWidget);
    await tester.tap(find.text('开启提醒'));
    await tester.pumpAndSettle();
    await result;
    expect(calls.last.method, 'enable');
    final entries = calls.last.arguments['entries'] as Map;
    expect(entries.values.single, '牛顿环、光栅衍射，请于1月4日截止前提交。');
  });

  testWidgets('仅在成功切换后显示顶部胶囊，2 秒后消失', (tester) async {
    const channel = MethodChannel('cqut/report_reminders');
    final messenger = tester.binding.defaultBinaryMessenger;
    var enabled = false;
    var allowed = false;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'status') {
        return {'enabled': enabled, 'allowed': allowed};
      }
      enabled = call.method == 'enable';
      return enabled && allowed;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: Text('课表'))),
    );

    Future<void> choose(String label) async {
      final result = ReportReminders.configure(
        tester.element(find.text('课表')),
        TermCalendar.cqutFall2026,
        [],
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await tester.pump();
      await result;
      await tester.pump(const Duration(milliseconds: 350));
    }

    await choose('暂不开启');
    expect(find.text('提醒功能已关闭'), findsNothing);
    await choose('开启提醒');
    expect(find.text('提醒功能已开启'), findsNothing);
    allowed = true;
    enabled = false;
    await choose('开启提醒');
    final message = find.text('提醒功能已开启');
    expect(tester.getCenter(message).dy, lessThan(100));
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(message, findsNothing);
    await choose('知道了');
    expect(message, findsNothing);
    await choose('关闭提醒');
    expect(find.text('提醒功能已关闭'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('提醒功能已关闭'), findsNothing);
  });

  test('实验次日起计四个工作日，提前一个自然日北京时间八点提醒', () {
    final calendar = TermCalendar(DateTime.utc(2026, 12, 28));
    final expected = [
      DateTime.utc(2026, 12, 31),
      DateTime.utc(2027, 1, 3),
      DateTime.utc(2027, 1, 4),
      DateTime.utc(2027, 1, 5),
      DateTime.utc(2027, 1, 6),
      DateTime.utc(2027, 1, 6),
      DateTime.utc(2027, 1, 6),
    ];
    for (var day = 1; day <= 7; day++) {
      final lab = Course(
        name: '牛顿环',
        week: 1,
        weekday: day,
        startTime: '19:00',
        endTime: '21:15',
        location: '',
        teacher: '',
      );
      expect(reportReminderTime(calendar, lab), expected[day - 1]);
    }
  });
}
