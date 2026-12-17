import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/course.dart';
import '../models/term_calendar.dart';
import '../widgets/reminder_feedback.dart';

// TermCalendar represents civil dates at midnight UTC. 08:00 in Chongqing
// is midnight UTC on the same date.
DateTime reportReminderTime(TermCalendar calendar, Course lab) {
  var date = calendar
      .mondayForWeek(lab.week)
      .add(Duration(days: lab.weekday - 1));
  var remaining = 4;
  while (remaining > 0) {
    date = date.add(const Duration(days: 1));
    if (date.weekday <= DateTime.friday) remaining--;
  }
  return date.subtract(const Duration(days: 1));
}

// Older backups store document labs and physics labs together. Match full
// project names so e.g. a digital electronics project cannot match a substring.
const _legacyPhysicsProjects = {
  '测量误差与实验数据处理',
  '迈克尔逊干涉仪的调整与使用',
  '电压补偿在伏安法测电阻中的应用',
  '虚拟实验单摆测量重力加速度',
  '单摆测量重力加速度',
  '用牛顿环法测球面的曲率半径',
  '牛顿环',
  '液体表面张力系数的测定',
  '变温霍尔效应及其参数测定',
  '数字示波器的使用',
  '扭摆法测物体转动惯量',
  '双棱镜干涉',
  '波尔共振',
  '组装惠斯登电桥测电阻',
  'RLC串联谐振',
  '霍尔位移传感器测杨氏模量',
  '光学综合实验',
  '光栅衍射',
};

bool isPhysicsLab(Course course) {
  if (course.kind != CourseKind.lab) return false;
  if (course.physicsLab case final known?) return known;
  final name = course.name
      .replaceAll(RegExp(r'[\s\-—–－]'), '')
      .replaceAll('霍耳', '霍尔')
      .toUpperCase();
  return name.startsWith('大学物理实验') ||
      name.startsWith('物理实验') ||
      _legacyPhysicsProjects.contains(name);
}

class ReportReminders {
  static const _channel = MethodChannel('cqut/report_reminders');

  static Future<void> configure(
    BuildContext context,
    TermCalendar calendar,
    List<Course> labs, {
    bool startup = false,
    bool syncOnly = false,
  }) async {
    try {
      final status = await _channel.invokeMapMethod<String, dynamic>('status');
      if (!context.mounted || status == null) return;
      final enabled = status['enabled'] == true;
      final sync = syncOnly || (startup && status['seen'] == true);
      if (sync && !enabled) return;
      final physicsLabs = labs.where(isPhysicsLab).toList();
      var method = 'sync';
      if (!sync) {
        if (ModalRoute.of(context)?.isCurrent != true) return;
        final blocked = enabled && status['allowed'] != true;
        final choice = await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (context) => AlertDialog(
            title: const Text('物理实验报告提醒'),
            scrollable: true,
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '从实验次日起算，第 4 个工作日截止，跳过周六、周日。截止前一天早上 8 点（北京时间）提醒你，周末也会提醒。',
                ),
                const SizedBox(height: 12),
                if (blocked) const Text('系统通知已关闭，请允许通知后接收提醒。'),
                Text(
                  physicsLabs.isEmpty
                      ? '暂未识别到物理实验。开启后，直接导入或截图导入物理实验即可自动安排提醒。'
                      : '已识别到 ${physicsLabs.length} 次物理实验。',
                ),
                const Text('可随时在「更多」中调整。'),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(enabled ? '关闭提醒' : '暂不开启'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(
                  blocked
                      ? '允许通知'
                      : enabled
                      ? '知道了'
                      : '开启提醒',
                ),
              ),
            ],
          ),
        );
        if (choice == null || (choice && enabled && !blocked)) return;
        method = choice ? 'enable' : 'disable';
      }
      final groups = <DateTime, Set<String>>{};
      for (final lab in physicsLabs) {
        final time = reportReminderTime(calendar, lab);
        groups.putIfAbsent(time, () => <String>{}).add(lab.name);
      }
      final entries = <String, String>{};
      for (final item in groups.entries) {
        final deadline = item.key.add(const Duration(days: 1));
        entries[item.key.millisecondsSinceEpoch.toString()] =
            '${item.value.join('、')}，请于${deadline.month}月${deadline.day}日截止前提交。';
      }
      final allowed = await _channel.invokeMethod<bool>(method, {
        'entries': entries,
      });
      if (!context.mounted || sync) return;
      if (method == 'enable' && allowed == true) {
        ReminderFeedback.show(context, enabled: true);
      } else if (method == 'disable' && enabled) {
        ReminderFeedback.show(context, enabled: false);
      }
    } on PlatformException {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('提醒设置失败，请在「更多」中重试。')));
      }
    } on MissingPluginException {
      // The notification channel is only registered on Android.
    }
  }
}
