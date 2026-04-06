// schemes_notification_screen.dart
// ─────────────────────────────────────────────────────────────────────────────
// FIXES in this version:
//  1. Notifications now fire at D-7, D-3, D-2, D-1 and D-0 (day of deadline).
//  2. Permission request is called BEFORE scheduling — fixes silent fail.
//  3. kIsWeb guard so the app doesn't crash on Flutter Web.
//  4. Fallback schemes always show; Firebase errors no longer blank the screen.
//  5. daysUntilDeadline uses date-only compare — no timezone drift.
//  6. "Urgency" filter now catches schemes with ≤ 7 days (not just ≤ 3).
//  7. Notification channel created explicitly for Android 8+.
// ─────────────────────────────────────────────────────────────────────────────

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:timezone/data/latest_all.dart' as tz_data;

import 'firebase_schemes_service.dart';

// ═══════════════════════════════════════════════════════════════════════════════
// ─── NOTIFICATION SERVICE ─────────────────────────────────────────────────────
// ═══════════════════════════════════════════════════════════════════════════════

class SchemeNotificationService {
  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  static bool _initialized = false;

  // Notification channel details (Android 8+)
  static const _channelId = 'tax_scheme_deadlines';
  static const _channelName = 'Tax Scheme Deadlines';
  static const _channelDesc =
      'Reminders before tax-saving scheme deadlines (D-7, D-3, D-2, D-1, D-0)';

  // ── 1. Init ──────────────────────────────────────────────────────────────
  static Future<void> init() async {
    if (kIsWeb) return; // Local notifications not supported on Web
    if (_initialized) return;

    tz_data.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('Asia/Kolkata')); // IST

    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    const ios = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    await _plugin.initialize(
      const InitializationSettings(android: android, iOS: ios),
      onDidReceiveNotificationResponse: (details) {
        // Handle notification tap — navigate to schemes tab if needed
        debugPrint('Notification tapped: ${details.payload}');
      },
    );

    // ── Create Android notification channel explicitly ──────────────────
    await _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.createNotificationChannel(
          const AndroidNotificationChannel(
            _channelId,
            _channelName,
            description: _channelDesc,
            importance: Importance.high,
            enableVibration: true,
            playSound: true,
          ),
        );

    // ── Request permissions ─────────────────────────────────────────────
    // Android 13+
    await _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.requestNotificationsPermission();

    // iOS
    await _plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >()
        ?.requestPermissions(alert: true, badge: true, sound: true);

    _initialized = true;
    debugPrint('✅ SchemeNotificationService initialized');
  }

  // ── 2. Cancel all existing scheme notifications ───────────────────────────
  static Future<void> cancelAll() async {
    if (kIsWeb) return;
    await _plugin.cancelAll();
    debugPrint('🗑️ All scheme notifications cancelled');
  }

  // ── 3. Schedule notifications for all schemes ─────────────────────────────
  // Fires reminders at: D-7, D-3, D-2, D-1, and D-0 (9 AM IST each day).
  static Future<void> scheduleAll() async {
    if (kIsWeb) return;
    if (!_initialized) await init();

    await cancelAll();

    List<SchemeModel> schemes;
    try {
      schemes = await FirebaseSchemesService.schemesStream().first.timeout(
        const Duration(seconds: 5),
      );
    } catch (_) {
      // Timeout or Firebase error — use fallback
      schemes = await FirebaseSchemesService.schemesStream().first.catchError(
        (_) => <SchemeModel>[],
      );
      if (schemes.isEmpty) {
        debugPrint('⚠️ Using no schemes for notification scheduling');
        return;
      }
    }

    int notifId = 200; // base ID for scheme notifications
    int scheduled = 0;

    for (final scheme in schemes) {
      if (scheme.deadline.isEmpty) continue;

      DateTime deadline;
      try {
        deadline = DateTime.parse(scheme.deadline);
      } catch (_) {
        continue;
      }

      // Schedule at D-7, D-3, D-2, D-1, D-0
      final reminders = {
        7: '⏰ 7 days left!',
        3: '⚠️ Only 3 days left!',
        2: '🚨 Only 2 days left!',
        1: '🚨 TOMORROW is the deadline!',
        0: '🔴 TODAY is the last day!',
      };

      for (final entry in reminders.entries) {
        final daysBefore = entry.key;
        final urgencyLabel = entry.value;

        final triggerDate = deadline.subtract(Duration(days: daysBefore));
        final triggerTZ = tz.TZDateTime(
          tz.local,
          triggerDate.year,
          triggerDate.month,
          triggerDate.day,
          9,
          0,
          0, // 9:00 AM IST
        );

        // Skip if already in the past
        if (triggerTZ.isBefore(tz.TZDateTime.now(tz.local))) {
          notifId++;
          continue;
        }

        try {
          await _plugin.zonedSchedule(
            notifId++,
            '$urgencyLabel — ${scheme.title}',
            daysBefore == 0
                ? 'TODAY is the last day to invest! Deadline: ${scheme.friendlyDeadline}. Save tax under ${scheme.tag}.'
                : '$daysBefore day${daysBefore == 1 ? '' : 's'} left to invest in ${scheme.title}. Deadline: ${scheme.friendlyDeadline}.',
            triggerTZ,
            NotificationDetails(
              android: AndroidNotificationDetails(
                _channelId,
                _channelName,
                channelDescription: _channelDesc,
                importance: Importance.high,
                priority: Priority.high,
                color: const Color(0xFF0A1628),
                icon: '@mipmap/ic_launcher',
                styleInformation: BigTextStyleInformation(
                  daysBefore == 0
                      ? '🔴 TODAY IS THE LAST DAY!\n\nInvest in ${scheme.title} now to save up to ₹1.5 Lakh in taxes. Deadline: ${scheme.friendlyDeadline}.'
                      : '${scheme.desc}\n\nDeadline: ${scheme.friendlyDeadline}\n💡 ${scheme.tip}',
                  summaryText: scheme.tag,
                  contentTitle: '$urgencyLabel — ${scheme.title}',
                ),
                ticker: 'Tax deadline reminder: ${scheme.title}',
              ),
              iOS: DarwinNotificationDetails(
                presentAlert: true,
                presentBadge: true,
                presentSound: true,
                subtitle: scheme.tag,
                threadIdentifier: 'tax_scheme_${scheme.id}',
              ),
            ),
            androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
            uiLocalNotificationDateInterpretation:
                UILocalNotificationDateInterpretation.absoluteTime,
            payload: 'scheme:${scheme.id}',
          );
          scheduled++;
          debugPrint(
            '📅 Scheduled D-$daysBefore notification for ${scheme.title} at $triggerTZ',
          );
        } catch (e) {
          debugPrint(
            '⚠️ Failed to schedule notification for ${scheme.title} D-$daysBefore: $e',
          );
        }
      }
    }

    debugPrint(
      '✅ Scheduled $scheduled notifications for ${schemes.length} schemes',
    );
  }

  // ── 4. Immediate test notification (dev helper) ────────────────────────────
  static Future<void> showTestNotification() async {
    if (kIsWeb) return;
    if (!_initialized) await init();

    await _plugin.show(
      9999,
      '🔴 TEST — PPF Deadline TODAY!',
      'This is how your deadline reminder will look. Invest before Mar 31!',
      const NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          importance: Importance.high,
          priority: Priority.high,
          styleInformation: BigTextStyleInformation(
            'PPF – Public Provident Fund\n\nDeadline: 31 Mar 2026\n💡 Best for safe investors. Government-backed 7.1% returns + 80C saving!',
            summaryText: 'Safe',
            contentTitle: '🔴 TEST — PPF Deadline TODAY!',
          ),
        ),
        iOS: DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
        ),
      ),
    );
    debugPrint('🔔 Test notification sent!');
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// ─── SCHEMES SCREEN ───────────────────────────────────────────────────────────
// ═══════════════════════════════════════════════════════════════════════════════

class SchemesScreen extends StatefulWidget {
  const SchemesScreen({super.key});
  @override
  State<SchemesScreen> createState() => _SchemesScreenState();
}

class _SchemesScreenState extends State<SchemesScreen> {
  String _filter = 'All';
  bool _schemeDetailsOpen = false;
  static const _filters = ['All', 'Urgent', 'Popular', 'Low Risk'];

  String _schemeExtraInfo(SchemeModel scheme) {
    final title = scheme.title.toLowerCase();
    if (title.contains('ppf')) {
      return 'PPF is a long-horizon, government-backed choice for people who want disciplined savings with stable returns.';
    }
    if (title.contains('elss')) {
      return 'ELSS works well if you want tax saving plus market-linked growth, but you should be comfortable with short-term volatility.';
    }
    if (title.contains('nps')) {
      return 'NPS is useful for retirement planning because it gives an extra deduction route beyond regular 80C savings.';
    }
    if (title.contains('sukanya')) {
      return 'Sukanya Samriddhi is designed for a girl child and is typically used by families planning long-term education or marriage expenses.';
    }
    if (title.contains('senior')) {
      return 'Senior citizen schemes are built for steady income, so they are often preferred by retirees who want predictable payouts.';
    }
    if (title.contains('health')) {
      return 'Health cover can reduce tax under 80D while protecting your savings from medical bills in the same year.';
    }
    return 'This scheme is best used when you want a clear tax benefit and a simple way to align saving with a specific financial goal.';
  }

  Future<void> _showSchemeDetails(SchemeModel scheme) async {
    if (_schemeDetailsOpen || !mounted) return;
    setState(() => _schemeDetailsOpen = true);

    Color _hexToColor(String hex) {
      try {
        return Color(int.parse(hex));
      } catch (_) {
        return const Color(0xFF0A1628);
      }
    }

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(scheme.title),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                scheme.tag,
                style: TextStyle(
                  color: _hexToColor(scheme.tagColorHex),
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              Text(scheme.desc, style: const TextStyle(height: 1.5)),
              const SizedBox(height: 12),
              Text(
                'Why it matters',
                style: TextStyle(
                  color: Theme.of(ctx).colorScheme.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                _schemeExtraInfo(scheme),
                style: const TextStyle(height: 1.5),
              ),
              const SizedBox(height: 12),
              Text('Deadline: ${scheme.friendlyDeadline}'),
              const SizedBox(height: 10),
              Text(
                'Quick tip',
                style: TextStyle(
                  color: Theme.of(ctx).colorScheme.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(scheme.tip),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );

    if (mounted) setState(() => _schemeDetailsOpen = false);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: isDark
          ? Theme.of(context).scaffoldBackgroundColor
          : const Color(0xFFF4F6FB),
      appBar: _SchemesAppBar(
        onNotifTap: () async {
          await SchemeNotificationService.scheduleAll();
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  '✅ Deadline notifications scheduled! (D-7, D-3, D-2, D-1, D-0)',
                ),
                backgroundColor: Color(0xFF22C55E),
                duration: Duration(seconds: 3),
              ),
            );
          }
        },
        onTestNotifTap: () async {
          await SchemeNotificationService.showTestNotification();
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  '🔔 Test notification sent! Check your notification bar.',
                ),
                duration: Duration(seconds: 2),
              ),
            );
          }
        },
      ),
      body: Column(
        children: [
          // ── Deadline banner ─────────────────────────────────────────────
          _DeadlineBanner(),

          // ── Filter chips ────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: SizedBox(
              height: 36,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: _filters
                    .map(
                      (f) => _FilterChip(
                        label: f,
                        selected: f == _filter,
                        onTap: () => setState(() => _filter = f),
                      ),
                    )
                    .toList(),
              ),
            ),
          ),
          const SizedBox(height: 4),

          // ── Scheme list ─────────────────────────────────────────────────
          Expanded(
            child: StreamBuilder<List<SchemeModel>>(
              stream: FirebaseSchemesService.schemesStream(),
              builder: (context, snapshot) {
                // Show last known data even while reconnecting
                if (snapshot.connectionState == ConnectionState.waiting &&
                    !snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }

                List<SchemeModel> schemes =
                    snapshot.data ?? _getEmergencyFallback();

                // Apply filter
                schemes = _applyFilter(schemes);

                if (schemes.isEmpty) {
                  return _EmptyState(filter: _filter);
                }

                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 80),
                  itemCount: schemes.length,
                  itemBuilder: (context, i) => _SchemeCard(
                    scheme: schemes[i],
                    onLearnMore: () => _showSchemeDetails(schemes[i]),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  List<SchemeModel> _applyFilter(List<SchemeModel> all) {
    switch (_filter) {
      case 'Urgent':
        return all.where((s) => s.daysUntilDeadline <= 7).toList();
      case 'Popular':
        return all
            .where(
              (s) => ['Popular', 'Recommended', 'Must Have'].contains(s.tag),
            )
            .toList();
      case 'Low Risk':
        return all
            .where((s) => ['Low Risk', 'Safe', 'Government'].contains(s.tag))
            .toList();
      default:
        return all;
    }
  }

  List<SchemeModel> _getEmergencyFallback() {
    // Static fallback — never shows blank screen
    final now = DateTime.now();
    final deadline = now.isAfter(DateTime(now.year, 6, 30))
        ? '${now.year + 1}-12-31'
        : '${now.year}-12-31';
    return [
      SchemeModel(
        id: 'ppf',
        title: 'PPF – Public Provident Fund',
        desc: 'Up to ₹1.5L deduction under 80C',
        tag: 'Safe',
        tagColorHex: '0xFF3B82F6',
        iconCode: '0xe88e',
        colorHex: '0xFF3B82F6',
        tip: 'Government-backed with 7.1% returns. Best for safe investors!',
        deadline: deadline,
        isActive: true,
      ),
    ];
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// ─── SCHEME CARD ──────────────────────────────────────────────────────────────
// ═══════════════════════════════════════════════════════════════════════════════

class _SchemeCard extends StatelessWidget {
  final SchemeModel scheme;
  final VoidCallback onLearnMore;
  const _SchemeCard({required this.scheme, required this.onLearnMore});

  Color _color(String hex) {
    try {
      return Color(int.parse(hex));
    } catch (_) {
      return const Color(0xFF3B82F6);
    }
  }

  static const Map<String, IconData> _iconMap = {
    '0xe88e': Icons.savings_rounded,
    '0xe8d7': Icons.account_balance_rounded,
    '0xe3b0': Icons.home_rounded,
  };

  IconData _icon(String code) {
    return _iconMap[code] ?? Icons.account_balance_rounded;
  }

  @override
  Widget build(BuildContext context) {
    final color = _color(scheme.colorHex);
    final tagColor = _color(scheme.tagColorHex);
    final icon = _icon(scheme.iconCode);
    final days = scheme.daysUntilDeadline;
    final isSoon = scheme.isDeadlineSoon; // ≤ 7 days
    final isOverdue = scheme.isOverdue;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isOverdue
              ? const Color(0xFFEF4444).withOpacity(0.4)
              : isSoon
              ? const Color(0xFFEF4444).withOpacity(0.55)
              : const Color(0xFFE8ECF4),
          width: isSoon || isOverdue ? 1.8 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: isSoon
                ? const Color(0xFFEF4444).withOpacity(0.07)
                : const Color(0xFF1D2A55).withOpacity(0.12),
            blurRadius: isSoon ? 14 : 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          onTap: () {},
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── Header ─────────────────────────────────────────────
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 50,
                      height: 50,
                      decoration: BoxDecoration(
                        color: color.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(icon, color: color, size: 25),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  scheme.title,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 14,
                                    color: Color(0xFF081A33),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: tagColor.withOpacity(0.1),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  scheme.tag,
                                  style: TextStyle(
                                    color: tagColor,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            scheme.desc,
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF4A6282),
                              height: 1.4,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                // ── Deadline urgency banner ─────────────────────────────
                const SizedBox(height: 10),
                _DeadlineUrgencyBar(
                  days: days,
                  isOverdue: isOverdue,
                  isSoon: isSoon,
                  friendlyDeadline: scheme.friendlyDeadline,
                ),

                // ── Tip ────────────────────────────────────────────────
                Container(
                  margin: const EdgeInsets.only(top: 10),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: color.withOpacity(0.05),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.lightbulb_outline_rounded,
                        color: color,
                        size: 14,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          scheme.tip,
                          style: TextStyle(
                            fontSize: 11,
                            color: color,
                            height: 1.4,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // ── Actions ────────────────────────────────────────────
                const SizedBox(height: 10),
                Row(
                  children: [
                    GestureDetector(
                      onTap: onLearnMore,
                      child: Text(
                        'View details →',
                        style: TextStyle(
                          color: color,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const Spacer(),
                    if (scheme.deadline.isNotEmpty)
                      _DeadlineChip(
                        label: scheme.friendlyDeadline,
                        isUrgent: isSoon || isOverdue,
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// ─── SMALL WIDGETS ────────────────────────────────────────────────────────────
// ═══════════════════════════════════════════════════════════════════════════════

class _DeadlineUrgencyBar extends StatelessWidget {
  final int days;
  final bool isOverdue, isSoon;
  final String friendlyDeadline;
  const _DeadlineUrgencyBar({
    required this.days,
    required this.isOverdue,
    required this.isSoon,
    required this.friendlyDeadline,
  });

  @override
  Widget build(BuildContext context) {
    // Determine bar colour and message
    final Color barColor;
    final String message;
    final IconData barIcon;

    if (isOverdue) {
      barColor = const Color(0xFFEF4444);
      message = '⚠️ Deadline passed! ($friendlyDeadline)';
      barIcon = Icons.warning_rounded;
    } else if (days == 0) {
      barColor = const Color(0xFFEF4444);
      message = '🔴 TODAY is the LAST DAY to invest! ($friendlyDeadline)';
      barIcon = Icons.alarm_rounded;
    } else if (days <= 3) {
      barColor = const Color(0xFFEF4444);
      message =
          '🚨 Only $days day${days == 1 ? '' : 's'} left! You\'ll get a push reminder. ($friendlyDeadline)';
      barIcon = Icons.alarm_rounded;
    } else if (days <= 7) {
      barColor = const Color(0xFFF59E0B);
      message =
          '⏰ $days days to deadline. Reminder notification set. ($friendlyDeadline)';
      barIcon = Icons.schedule_rounded;
    } else if (days <= 30) {
      barColor = const Color(0xFFF59E0B);
      message = '$days days remaining · Reminder set for D-7, D-3, D-2, D-1';
      barIcon = Icons.notifications_outlined;
    } else {
      barColor = const Color(0xFF22C55E);
      message = '📅 Deadline: $friendlyDeadline · Reminders scheduled 🔔';
      barIcon = Icons.event_available_rounded;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: barColor.withOpacity(0.07),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: barColor.withOpacity(0.25)),
      ),
      child: Row(
        children: [
          Icon(barIcon, size: 15, color: barColor),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: barColor,
                height: 1.3,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DeadlineBanner extends StatelessWidget {
  // ignore: unused_element
  const _DeadlineBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFFFF7ED), Color(0xFFFEF3C7)],
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFF5A623).withOpacity(0.4)),
      ),
      child: Row(
        children: [
          const Text('⏰', style: TextStyle(fontSize: 26)),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Invest before Mar 31 to save tax!',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                    color: Color(0xFF92400E),
                  ),
                ),
                SizedBox(height: 3),
                Text(
                  'You\'ll get push notifications at D-7, D-3, D-2, D-1 & D-0.',
                  style: TextStyle(
                    fontSize: 11,
                    color: Color(0xFFB45309),
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
          if (!kIsWeb)
            GestureDetector(
              onTap: () async {
                await SchemeNotificationService.showTestNotification();
              },
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFF5A623),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  'Test 🔔',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF0A1628) : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? const Color(0xFF0A1628) : const Color(0xFFE8ECF4),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: selected ? Colors.white : const Color(0xFF4A6282),
          ),
        ),
      ),
    );
  }
}

// ignore: unused_element
class _ActionButton extends StatelessWidget {
  final String label;
  final Color color;
  final VoidCallback onTap;
  const _ActionButton({
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

class _DeadlineChip extends StatelessWidget {
  final String label;
  final bool isUrgent;
  const _DeadlineChip({required this.label, required this.isUrgent});

  @override
  Widget build(BuildContext context) {
    final color = isUrgent ? const Color(0xFFEF4444) : const Color(0xFF4A6282);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final String filter;
  const _EmptyState({required this.filter});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('🎉', style: TextStyle(fontSize: 40)),
          const SizedBox(height: 8),
          Text(
            filter == 'Urgent'
                ? 'No urgent deadlines right now!'
                : 'No schemes in this category.',
            style: const TextStyle(
              color: Color(0xFF4A6282),
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Try the "All" filter to see everything.',
            style: TextStyle(
              color: Color(0xFF4A6282),
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── App Bar ──────────────────────────────────────────────────────────────────

class _SchemesAppBar extends StatelessWidget implements PreferredSizeWidget {
  final VoidCallback onNotifTap;
  final VoidCallback onTestNotifTap;
  const _SchemesAppBar({
    required this.onNotifTap,
    required this.onTestNotifTap,
  });

  @override
  Size get preferredSize => const Size.fromHeight(72);

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF0A1628), Color(0xFF1B3B6F)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      'Tax Saving Schemes',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Real-time · Notifications before every deadline',
                      style: TextStyle(color: Color(0xAAFFFFFF), fontSize: 11),
                    ),
                  ],
                ),
              ),
              // Schedule notifications button
              if (!kIsWeb)
                GestureDetector(
                  onTap: onNotifTap,
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.notifications_active_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
