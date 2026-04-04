import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'dart:math';
import 'dart:convert';
import 'dart:io';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:image_picker/image_picker.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'firebase_options.dart';
import 'schemes_notification_screen.dart';
import 'user_auth_screen.dart';
import 'auth_service.dart';
import 'tax_rag_service.dart';
import 'llm_chat_service.dart';
import 'chat_history_repository.dart';
import 'tax_knowledge_base.dart';
import 'pdf_service.dart';
import 'pdf_upload_screen.dart';

const List<String> _globalKnowledgePdfPaths = [
  'assests/Knowlegde/union-budget-2026-27-catapulting-indias-next-growth-leap.pdf',
  'assests/Knowlegde/TDS & TCS Rate Chart w.e.f 01-04-2026.pdf',
  'assests/Knowlegde/NEW INCOME TAX ACT  2025 VS OLD INCOME TAX ACT  1961 DIFFERENCES.pdf',
  'assests/Knowlegde/India Union Budget 2026-27 (KPMG Analysis).pdf',
  'assests/Knowlegde/EY_Alert_Union_Budget_2026_27_1770017147.pdf',
];
const String _globalSeedFlagKey = 'global_knowledge_seeded_v1';

void main() async {
  debugPrint("App starting...");
  WidgetsFlutterBinding.ensureInitialized();

  debugPrint("Loading Environment...");
  try {
    await dotenv.load(fileName: ".env");
  } catch (e) {
    debugPrint("Dotenv load error: $e");
  }

  debugPrint("Initializing Firebase...");
  // ── Ensure Firebase is initialized before any other Firebase calls ─────
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    }
    debugPrint("Firebase initialized successfully.");
  } catch (e) {
    debugPrint("Firebase init error: $e");
  }

  debugPrint("Initializing TaxKnowledgeBase...");
  await TaxKnowledgeBase.init();
  await _seedGlobalKnowledgeIfNeeded();

  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
    ),
  );

  if (!kIsWeb) {
    debugPrint("Initializing Notifications...");
    await SchemeNotificationService.init();

    debugPrint("Loading Profile...");
    final profile = await ProfileRepository.load();
    if (profile.notificationsEnabled) {
      debugPrint("Scheduling Notifications...");
      await SchemeNotificationService.scheduleAll();
    }
  }

  debugPrint("Running App...");
  runApp(const ThemeWrapper());
}

Future<void> _seedGlobalKnowledgeIfNeeded() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final alreadySeeded = prefs.getBool(_globalSeedFlagKey) ?? false;
    if (alreadySeeded) return;

    final result = await PdfService().processPdfAssetsFromPaths(
      _globalKnowledgePdfPaths,
      scope: TaxChunkScope.global,
    );

    if (result.chunksCreated > 0) {
      await prefs.setBool(_globalSeedFlagKey, true);
      debugPrint(
        'Global knowledge seeded: ${result.filesProcessed} files, ${result.chunksCreated} chunks.',
      );
    }
  } catch (e) {
    debugPrint('Global knowledge seed failed: $e');
  }
}

class ThemeWrapper extends StatefulWidget {
  const ThemeWrapper({super.key});
  @override
  State<ThemeWrapper> createState() => _ThemeWrapperState();
}

class _ThemeWrapperState extends State<ThemeWrapper> {
  ThemeMode _themeMode = ThemeMode.light;

  @override
  void initState() {
    super.initState();
    _loadTheme();
  }

  Future<void> _loadTheme() async {
    final prefs = await SharedPreferences.getInstance();
    final isDark = prefs.getBool('is_dark_theme') ?? false;
    setState(() {
      _themeMode = isDark ? ThemeMode.dark : ThemeMode.light;
    });
  }

  void toggleTheme() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _themeMode = _themeMode == ThemeMode.light
          ? ThemeMode.dark
          : ThemeMode.light;
      prefs.setBool('is_dark_theme', _themeMode == ThemeMode.dark);
    });
  }

  @override
  Widget build(BuildContext context) {
    return TaxApp(themeMode: _themeMode, onThemeToggle: toggleTheme);
  }
}

// ─── THEME & CONSTANTS ────────────────────────────────────────────────────────

class AppColors {
  static const navy = Color(0xFF0A1628);
  static const navyLight = Color(0xFF132338);
  static const gold = Color(0xFFF5A623);
  static const goldLight = Color(0xFFFFD080);
  static const teal = Color(0xFF00C9A7);
  static const surface = Color(0xFFF4F6FB);
  static const cardBg = Color(0xFFFFFFFF);
  static const textPrimary = Color(0xFF0A1628);
  static const textSecondary = Color(0xFF6B7A99);
  static const divider = Color(0xFFE8ECF4);
  static const success = Color(0xFF22C55E);
  static const warning = Color(0xFFF59E0B);
  static const error = Color(0xFFEF4444);
  static const beginner = Color(0xFF6366F1);

  /// Dashboard mockup palette
  static const dashboardNavy = Color(0xFF1A1F2B);
  static const bannerLavender = Color(0xFFE8EAF6);
  static const tipBgYellow = Color(0xFFFFF9C4);
  static const tipBgTeal = Color(0xFFE0F2F1);
  static const tipBgPurple = Color(0xFFEDE7F6);
}

// ─── GRADIENT APP BAR ─────────────────────────────────────────────────────────

class GradientAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  final String subtitle;
  final List<Widget>? actions;

  const GradientAppBar({
    super.key,
    required this.title,
    required this.subtitle,
    this.actions,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [AppColors.navy, Color(0xFF1B3B6F)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              if (Navigator.canPop(context))
                IconButton(
                  icon: const Icon(
                    Icons.arrow_back_ios_new_rounded,
                    color: Colors.white,
                    size: 20,
                  ),
                  onPressed: () => Navigator.pop(context),
                ),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.7),
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              if (actions != null) ...actions!,
            ],
          ),
        ),
      ),
    );
  }

  @override
  Size get preferredSize => const Size.fromHeight(75);
}

// ─── USER PROFILE SERVICE ─────────────────────────────────────────────────────

class UserProfile {
  String fullName;
  String email;
  String phone;
  String pan;
  String dateOfBirth;
  String aadhaar;
  String financialYear;
  String profilePhotoPath;
  String gender; // 'Male', 'Female', or 'None'
  bool notificationsEnabled;
  int itrsFiledCount;

  UserProfile({
    this.fullName = '',
    this.email = '',
    this.phone = '',
    this.pan = '',
    this.dateOfBirth = '',
    this.aadhaar = '',
    this.financialYear = '2025–26',
    this.profilePhotoPath = '',
    this.gender = 'None',
    this.notificationsEnabled = true,
    this.itrsFiledCount = 0,
  });

  Map<String, dynamic> toJson() => {
    'fullName': fullName,
    'email': email,
    'phone': phone,
    'pan': pan,
    'dateOfBirth': dateOfBirth,
    'aadhaar': aadhaar,
    'financialYear': financialYear,
    'profilePhotoPath': profilePhotoPath,
    'gender': gender,
    'notificationsEnabled': notificationsEnabled,
    'itrsFiledCount': itrsFiledCount,
  };

  factory UserProfile.fromJson(Map<String, dynamic> json) => UserProfile(
    fullName: json['fullName'] ?? '',
    email: json['email'] ?? '',
    phone: json['phone'] ?? '',
    pan: json['pan'] ?? '',
    dateOfBirth: json['dateOfBirth'] ?? '',
    aadhaar: json['aadhaar'] ?? '',
    financialYear: json['financialYear'] ?? '2025–26',
    profilePhotoPath: json['profilePhotoPath'] ?? '',
    gender: json['gender'] ?? 'None',
    notificationsEnabled: json['notificationsEnabled'] ?? true,
    itrsFiledCount: json['itrsFiledCount'] ?? 0,
  );
}

class ProfileRepository {
  static const _key = 'user_profile_v1';
  static final FirebaseFirestore _db = FirebaseFirestore.instance;

  static Future<UserProfile> load() async {
    final cached = await _loadLocal();
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return cached;

    try {
      final snap = await _db.collection('users').doc(user.uid).get();
      if (!snap.exists) {
        if (cached.email.isEmpty && user.email != null) {
          final updated = UserProfile.fromJson({
            ...cached.toJson(),
            'email': user.email!,
          });
          await save(updated);
          return updated;
        }
        return cached;
      }

      final data = snap.data() ?? const <String, dynamic>{};
      final merged = UserProfile.fromJson({
        ...cached.toJson(),
        ...data,
        'email': data['email'] ?? user.email ?? cached.email,
      });
      await _saveLocal(merged);
      return merged;
    } catch (_) {
      return cached;
    }
  }

  static Future<void> save(UserProfile profile) async {
    final normalized = _sanitize(profile);
    await _saveLocal(normalized);

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    await _db.collection('users').doc(user.uid).set({
      ..._profileToPublicJson(normalized),
      'uid': user.uid,
      'email': normalized.email.isNotEmpty ? normalized.email : user.email,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  static Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
  }

  static Future<UserProfile> update(Map<String, dynamic> fields) async {
    final current = await load();
    final merged = _sanitize(UserProfile.fromJson({
      ...current.toJson(),
      ...fields,
    }));
    await save(merged);
    return merged;
  }

  static Future<UserProfile> _loadLocal() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null || raw.trim().isEmpty) return UserProfile();
    try {
      return UserProfile.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return UserProfile();
    }
  }

  static Future<void> _saveLocal(UserProfile profile) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode(_profileToPublicJson(profile)));
  }

  static UserProfile _sanitize(UserProfile profile) => UserProfile(
    fullName: profile.fullName,
    email: profile.email,
    phone: profile.phone,
    financialYear: profile.financialYear,
    profilePhotoPath: profile.profilePhotoPath,
    gender: profile.gender,
    notificationsEnabled: profile.notificationsEnabled,
    itrsFiledCount: profile.itrsFiledCount,
  );

  static Map<String, dynamic> _profileToPublicJson(UserProfile profile) => {
    'fullName': profile.fullName,
    'email': profile.email,
    'phone': profile.phone,
    'financialYear': profile.financialYear,
    'profilePhotoPath': profile.profilePhotoPath,
    'gender': profile.gender,
    'notificationsEnabled': profile.notificationsEnabled,
    'itrsFiledCount': profile.itrsFiledCount,
  };
}

// ─── APP ROOT ─────────────────────────────────────────────────────────────────

class TaxApp extends StatelessWidget {
  final ThemeMode themeMode;
  final VoidCallback onThemeToggle;
  const TaxApp({
    super.key,
    required this.themeMode,
    required this.onThemeToggle,
  });

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'TaxEasy India',
      debugShowCheckedModeBanner: false,
      themeMode: themeMode,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.light,
        fontFamily: 'Roboto',
        colorScheme: ColorScheme.fromSeed(
          seedColor: AppColors.navy,
          brightness: Brightness.light,
          primary: AppColors.navy,
          secondary: AppColors.teal,
          surface: AppColors.surface,
        ),
        scaffoldBackgroundColor: AppColors.surface,
        navigationBarTheme: NavigationBarThemeData(
          backgroundColor: Colors.white,
          indicatorColor: AppColors.navy.withOpacity(0.1),
        ),
        appBarTheme: const AppBarTheme(
          centerTitle: false,
          elevation: 0,
          backgroundColor: AppColors.navy,
          foregroundColor: Colors.white,
          titleTextStyle: TextStyle(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.3,
          ),
        ),
        cardTheme: const CardThemeData(
          elevation: 0,
          color: AppColors.cardBg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(16)),
            side: BorderSide(color: AppColors.divider, width: 1),
          ),
        ),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        fontFamily: 'Roboto',
        colorScheme: ColorScheme.fromSeed(
          seedColor: AppColors.navy,
          brightness: Brightness.dark,
          primary: AppColors.navyLight,
          secondary: AppColors.teal,
          surface: const Color(0xFF0F172A),
        ),
        scaffoldBackgroundColor: const Color(0xFF0F172A),
        navigationBarTheme: NavigationBarThemeData(
          backgroundColor: const Color(0xFF1E293B),
          indicatorColor: Colors.white.withOpacity(0.1),
        ),
        appBarTheme: const AppBarTheme(
          centerTitle: false,
          elevation: 0,
          backgroundColor: Color(0xFF1E293B),
          foregroundColor: Colors.white,
          titleTextStyle: TextStyle(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.3,
          ),
        ),
        cardTheme: const CardThemeData(
          elevation: 0,
          color: Color(0xFF1E293B),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(16)),
            side: BorderSide(color: Color(0xFF334155), width: 1),
          ),
        ),
      ),
      home: StreamBuilder<User?>(
        stream: FirebaseAuth.instance.authStateChanges(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const _SplashScreen();
          }
          if (snapshot.hasData && snapshot.data != null) {
            return const MainNavigation();
          }
          return const UserAuthScreen();
        },
      ),
    );
  }
}

class _SplashScreen extends StatelessWidget {
  const _SplashScreen();
  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: AppColors.navy,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.account_balance_rounded, color: Colors.white, size: 48),
            SizedBox(height: 20),
            CircularProgressIndicator(color: Colors.white),
            SizedBox(height: 16),
            Text(
              'TaxEasy India',
              style: TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── MAIN NAVIGATION ──────────────────────────────────────────────────────────

class MainNavigation extends StatefulWidget {
  const MainNavigation({super.key});
  @override
  State<MainNavigation> createState() => _MainNavigationState();
}

class _MainNavigationState extends State<MainNavigation> {
  int _currentIndex = 0;

  final List<Widget> _screens = const [
    HomeScreen(),
    ChatScreen(),
    CalculatorsScreen(),
    SchemesScreen(),
    ProfileScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 250),
        child: KeyedSubtree(
          key: ValueKey(_currentIndex),
          child: _screens[_currentIndex],
        ),
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.08),
              blurRadius: 20,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: NavigationBar(
          selectedIndex: _currentIndex,
          onDestinationSelected: (i) => setState(() => _currentIndex = i),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.grid_view_rounded),
              selectedIcon: Icon(Icons.grid_view_rounded),
              label: 'Home',
            ),
            NavigationDestination(
              icon: Icon(Icons.speed_rounded),
              selectedIcon: Icon(Icons.speed_rounded),
              label: 'Assistant',
            ),
            NavigationDestination(
              icon: Icon(Icons.calculate_rounded),
              selectedIcon: Icon(Icons.calculate_rounded),
              label: 'Calculators',
            ),
            NavigationDestination(
              icon: Icon(Icons.workspace_premium_outlined),
              selectedIcon: Icon(Icons.workspace_premium),
              label: 'Schemes',
            ),
            NavigationDestination(
              icon: Icon(Icons.person_outline_rounded),
              selectedIcon: Icon(Icons.person_rounded),
              label: 'Profile',
            ),
          ],
        ),
      ),
    );
  }
}

// ─── SHARED WIDGETS ───────────────────────────────────────────────────────────

class _BeginnerTip extends StatefulWidget {
  final String term;
  final String plain;
  const _BeginnerTip({required this.term, required this.plain});
  @override
  State<_BeginnerTip> createState() => _BeginnerTipState();
}

class _BeginnerTipState extends State<_BeginnerTip> {
  bool _expanded = false;
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => setState(() => _expanded = !_expanded),
      child: AnimatedSize(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeInOut,
        child: Container(
          margin: const EdgeInsets.only(top: 6, bottom: 2),
          padding: EdgeInsets.symmetric(
            horizontal: 12,
            vertical: _expanded ? 10 : 6,
          ),
          decoration: BoxDecoration(
            color: AppColors.beginner.withOpacity(0.07),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppColors.beginner.withOpacity(0.2)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.lightbulb_outline_rounded,
                size: 14,
                color: AppColors.beginner,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _expanded
                          ? widget.term
                          : '${widget.term}  (tap to learn)',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppColors.beginner,
                      ),
                    ),
                    if (_expanded) ...[
                      const SizedBox(height: 4),
                      Text(
                        widget.plain,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                          height: 1.5,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Icon(
                _expanded ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
                size: 14,
                color: AppColors.beginner,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final String? actionLabel;
  const _SectionHeader({required this.title, this.actionLabel});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
            letterSpacing: 0.2,
          ),
        ),
        if (actionLabel != null)
          Text(
            actionLabel!,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.teal,
            ),
          ),
      ],
    );
  }
}

// ─── 1. HOME SCREEN ───────────────────────────────────────────────────────────

/// Subtle currency + document motif behind the dashboard header.
class _DashboardTaxPatternPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rupee = TextPainter(
      text: TextSpan(
        text: '₹',
        style: TextStyle(
          color: Colors.white.withOpacity(0.055),
          fontSize: 26,
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
    );
    for (var y = -24.0; y < size.height + 40; y += 52) {
      for (var x = -16.0; x < size.width + 40; x += 64) {
        rupee.layout();
        rupee.paint(canvas, Offset(x, y));
      }
    }

    final linePaint = Paint()
      ..color = Colors.white.withOpacity(0.04)
      ..strokeWidth = 1;
    for (var i = 0; i < 8; i++) {
      final dx = size.width * (0.08 + i * 0.11);
      canvas.drawLine(
        Offset(dx, 0),
        Offset(dx + size.height * 0.08, size.height),
        linePaint,
      );
    }

    final docPaint = Paint()
      ..color = Colors.white.withOpacity(0.035)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    for (var r = 0; r < 4; r++) {
      final ox = size.width * (0.15 + r * 0.22);
      final oy = size.height * (0.2 + r * 0.18);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(ox, oy, 36, 28),
          const Radius.circular(4),
        ),
        docPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _DashboardHeaderBackdrop extends StatelessWidget {
  final Widget child;

  const _DashboardHeaderBackdrop({required this.child});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: const BorderRadius.only(
        bottomLeft: Radius.circular(24),
        bottomRight: Radius.circular(24),
      ),
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          Positioned.fill(
            child: Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0xFF0A1628),
                    Color(0xFF132A3D),
                    Color(0xFF1A1F2B),
                  ],
                  stops: [0.0, 0.42, 1.0],
                ),
              ),
            ),
          ),
          Positioned(
            top: -40,
            right: -60,
            child: Container(
              width: 220,
              height: 220,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    AppColors.gold.withOpacity(0.14),
                    AppColors.gold.withOpacity(0.02),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            bottom: -30,
            left: -20,
            child: Container(
              width: 180,
              height: 180,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [AppColors.teal.withOpacity(0.1), Colors.transparent],
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: CustomPaint(painter: _DashboardTaxPatternPainter()),
          ),
          child,
        ],
      ),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String _greetingName = 'User';
  final PageController _tipsController = PageController(viewportFraction: 0.86);

  @override
  void initState() {
    super.initState();
    _loadGreetingName();
  }

  @override
  void dispose() {
    _tipsController.dispose();
    super.dispose();
  }

  Future<void> _loadGreetingName() async {
    final profile = await ProfileRepository.load();
    String raw = profile.fullName.trim();
    bool isProfileIncomplete = raw.isEmpty;

    if (raw.isEmpty) {
      raw = 'User';
    } else {
      raw = raw.split(RegExp(r'\s+')).first;
    }

    if (mounted) {
      setState(() {
        _greetingName = raw;
        _notificationsEnabled = profile.notificationsEnabled;
      });
      if (isProfileIncomplete) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Welcome! Please complete your profile first.'),
              duration: Duration(seconds: 4),
              backgroundColor: AppColors.warning,
            ),
          );
        });
      }
    }
  }

  Future<void> _openEfilingPortal() async {
    final uri = Uri.parse('https://www.incometax.gov.in/iec/foportal/');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  bool _notificationsEnabled = true;

  int _calendarDaysUntil(DateTime target) {
    final now = DateTime.now();
    final diff = target.difference(DateTime(now.year, now.month, now.day));
    return diff.inDays;
  }

  @override
  Widget build(BuildContext context) {
    final itrDays = _calendarDaysUntil(DateTime(2026, 7, 31));
    final advDays = _calendarDaysUntil(DateTime(2026, 3, 15));
    final insDays = _calendarDaysUntil(DateTime(2026, 9, 30));
    final tdsDays = _calendarDaysUntil(DateTime(2026, 8, 15));
    final auditDays = _calendarDaysUntil(DateTime(2026, 10, 15));

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                _DashboardHeaderBackdrop(
                  child: SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            _greetingName == 'User'
                                ? 'hello, Guest 👋'
                                : 'hello, $_greetingName 👋',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Tax Year Timeline',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white.withOpacity(0.72),
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 16),
                          const _TaxYearTimeline(),
                        ],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 20,
                  right: 20,
                  bottom: -22,
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: _openEfilingPortal,
                      borderRadius: BorderRadius.circular(16),
                      child: Ink(
                        decoration: BoxDecoration(
                          color: const Color(0xFF151B26).withOpacity(0.92),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: Colors.white.withOpacity(0.35),
                            width: 1.2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.18),
                              blurRadius: 16,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: 14,
                            horizontal: 20,
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.open_in_new_rounded,
                                color: Colors.white.withOpacity(0.9),
                                size: 18,
                              ),
                              const SizedBox(width: 10),
                              Text(
                                'Visit Official e-Filing Portal',
                                style: TextStyle(
                                  color: Colors.white.withOpacity(0.95),
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (!_notificationsEnabled)
            const SliverPadding(
              padding: EdgeInsets.fromLTRB(20, 40, 20, 0),
              sliver: SliverToBoxAdapter(child: _NotificationDashboardCard()),
            ),
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              20,
              _notificationsEnabled ? 40 : 20,
              20,
              0,
            ),
            sliver: const SliverToBoxAdapter(child: _DashboardBeginnerBanner()),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _SectionHeader(
                    title: 'Important Deadlines',
                    actionLabel: 'View All',
                  ),
                  const SizedBox(height: 12),
                  LayoutBuilder(
                    builder: (context, c) {
                      return SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(minWidth: c.maxWidth),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              _DeadlineStripCard(
                                label: 'ITR Filing Deadline',
                                date: 'Jul 31',
                                daysLeft: itrDays,
                                accent: AppColors.warning,
                              ),
                              const SizedBox(width: 12),
                              _DeadlineStripCard(
                                label: 'Advance Tax (Q4)',
                                date: 'Mar 15',
                                daysLeft: advDays,
                                accent: AppColors.error,
                              ),
                              const SizedBox(width: 12),
                              _DeadlineStripCard(
                                label: 'TDS/TCS Reconciliation',
                                date: 'Aug 15',
                                daysLeft: tdsDays,
                                accent: AppColors.teal,
                              ),
                              const SizedBox(width: 12),
                              _DeadlineStripCard(
                                label: 'Tax Audit Report (if applicable)',
                                date: 'Oct 15',
                                daysLeft: auditDays,
                                accent: const Color(0xFF7C3AED),
                              ),
                              const SizedBox(width: 12),
                              _DeadlineStripCard(
                                label: 'Health Insurance (80D) proofs',
                                date: 'Sep 30',
                                daysLeft: insDays,
                                accent: AppColors.teal,
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(12, 24, 12, 40),
            sliver: SliverToBoxAdapter(
              child: _HomeTipsCarousel(controller: _tipsController),
            ),
          ),
          const SliverToBoxAdapter(child: _EZTaxAIEcosystem()),
          const SliverPadding(padding: EdgeInsets.only(bottom: 100)),
        ],
      ),
    );
  }
}

class _EZTaxAIEcosystem extends StatelessWidget {
  const _EZTaxAIEcosystem();

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color = isDark ? Colors.white : AppColors.navy;

    return Container(
      height: 350,
      margin: const EdgeInsets.symmetric(vertical: 20),
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Outer dotted circles
          _Circle(size: 300, dotted: true, color: color.withOpacity(0.05)),
          _Circle(size: 220, dotted: true, color: color.withOpacity(0.1)),
          _Circle(
            size: 140,
            dotted: false,
            color: color.withOpacity(0.05),
            gradient: true,
          ),

          // Central Hub
          Container(
            width: 100,
            height: 100,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const LinearGradient(
                colors: [Color(0xFF0033CC), Color(0xFF001A66)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF0033CC).withOpacity(0.3),
                  blurRadius: 20,
                  spreadRadius: 5,
                ),
              ],
            ),
            child: const Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.psychology_rounded,
                  color: Colors.pinkAccent,
                  size: 32,
                ),
                SizedBox(height: 4),
                Text(
                  'EZTAX AI',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.2,
                  ),
                ),
              ],
            ),
          ),

          // Orbiting elements (Approximate positions from screenshot)
          _OrbitingNode(
            angle: -0.5,
            distance: 110,
            label: 'Accounting',
            icon: Icons.assignment_rounded,
            iconBg: const Color(0xFFE0F2F1),
            iconColor: Colors.brown,
          ),
          _OrbitingNode(
            angle: 0.2,
            distance: 120,
            label: 'TDS',
            icon: Icons.assignment_turned_in_rounded,
            iconBg: const Color(0xFFE8F5E9),
            iconColor: Colors.green,
          ),
          _OrbitingNode(
            angle: 2.2,
            distance: 115,
            label: 'Compliance',
            icon: Icons.shield_rounded,
            iconBg: const Color(0xFFF3E5F5),
            iconColor: Colors.blueAccent,
          ),
          _OrbitingNode(
            angle: 2.8,
            distance: 130,
            label: 'Income Tax',
            icon: Icons.account_balance_rounded,
            iconBg: const Color(0xFFE8EAF6),
            iconColor: Colors.indigo,
          ),
          _OrbitingNode(
            angle: 3.5,
            distance: 110,
            label: 'GST',
            icon: Icons.description_rounded,
            iconBg: const Color(0xFFFFF3E0),
            iconColor: Colors.orange,
          ),
        ],
      ),
    );
  }
}

class _Circle extends StatelessWidget {
  final double size;
  final bool dotted;
  final Color color;
  final bool gradient;

  const _Circle({
    required this.size,
    required this.dotted,
    required this.color,
    this.gradient = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: dotted
            ? Border.all(color: color, width: 1, style: BorderStyle.solid)
            : null,
        gradient: gradient
            ? RadialGradient(
                colors: [color.withOpacity(0.2), Colors.transparent],
                stops: const [0.5, 1.0],
              )
            : null,
      ),
      child: dotted
          ? CustomPaint(painter: _DottedCirclePainter(color: color))
          : null,
    );
  }
}

class _DottedCirclePainter extends CustomPainter {
  final Color color;
  _DottedCirclePainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;

    const dashWidth = 3.0;
    const dashSpace = 4.0;
    final radius = size.width / 2;
    final center = Offset(size.width / 2, size.height / 2);

    var currentAngle = 0.0;
    while (currentAngle < 2 * pi) {
      final startAngle = currentAngle;
      final sweepAngle = dashWidth / radius;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        startAngle,
        sweepAngle,
        false,
        paint,
      );
      currentAngle += sweepAngle + (dashSpace / radius);
    }
  }

  @override
  bool shouldRepaint(CustomPainter oldDelegate) => false;
}

class _OrbitingNode extends StatelessWidget {
  final double angle;
  final double distance;
  final String label;
  final IconData icon;
  final Color iconBg;
  final Color iconColor;

  const _OrbitingNode({
    required this.angle,
    required this.distance,
    required this.label,
    required this.icon,
    required this.iconBg,
    required this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Transform.translate(
      offset: Offset(distance * cos(angle), distance * sin(angle)),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E293B) : Colors.white,
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.08),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: iconBg,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Icon(icon, color: iconColor, size: 14),
            ),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: isDark ? Colors.white : AppColors.navy,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

enum _TimelinePhase { done, active, upcoming, pending }

class _TaxYearTimeline extends StatelessWidget {
  const _TaxYearTimeline();

  @override
  Widget build(BuildContext context) {
    const gap = 10.0;
    const n = 4;
    const items =
        <({IconData icon, String title, String blurb, _TimelinePhase phase})>[
          (
            icon: Icons.edit_note_rounded,
            title: 'Document Preparation',
            blurb: 'Gather Form 16, interest certificates, and expense proofs.',
            phase: _TimelinePhase.done,
          ),
          (
            icon: Icons.cloud_upload_rounded,
            title: 'Filing',
            blurb: 'Use the government portal to submit your completed ITR.',
            phase: _TimelinePhase.active,
          ),
          (
            icon: Icons.verified_user_outlined,
            title: 'Verification',
            blurb: 'Complete the mandatory e-verification after filing.',
            phase: _TimelinePhase.upcoming,
          ),
          (
            icon: Icons.settings_suggest_rounded,
            title: 'Processing',
            blurb: 'Income Tax Department processes and confirms your return.',
            phase: _TimelinePhase.pending,
          ),
        ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxW = constraints.maxWidth;
        final inner = maxW;
        var cardW = (inner - gap * (n - 1)) / n;
        cardW = cardW.clamp(154.0, 248.0);
        final rowW = n * cardW + gap * (n - 1);
        final fits = rowW <= inner + 0.5;

        final cards = <Widget>[];
        for (var i = 0; i < items.length; i++) {
          if (i > 0) cards.add(SizedBox(width: gap));
          final it = items[i];
          cards.add(
            SizedBox(
              width: cardW,
              height: 140,
              child: _TimelinePhaseCard(
                icon: it.icon,
                title: it.title,
                blurb: it.blurb,
                phase: it.phase,
                showBeam: it.phase == _TimelinePhase.active,
              ),
            ),
          );
        }

        if (fits) {
          return SizedBox(
            height: 140,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: cards,
            ),
          );
        }

        const scrollCardW = 176.0;
        final scrollRowW = n * scrollCardW + gap * (n - 1);
        final scrollCards = <Widget>[];
        for (var i = 0; i < items.length; i++) {
          if (i > 0) scrollCards.add(SizedBox(width: gap));
          final it = items[i];
          scrollCards.add(
            SizedBox(
              width: scrollCardW,
              height: 140,
              child: _TimelinePhaseCard(
                icon: it.icon,
                title: it.title,
                blurb: it.blurb,
                phase: it.phase,
                showBeam: it.phase == _TimelinePhase.active,
              ),
            ),
          );
        }

        return SizedBox(
          height: 140,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minWidth: maxW > scrollRowW ? maxW : scrollRowW,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: scrollCards,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _TimelinePhaseCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String blurb;
  final _TimelinePhase phase;
  final bool showBeam;

  const _TimelinePhaseCard({
    required this.icon,
    required this.title,
    required this.blurb,
    required this.phase,
    this.showBeam = false,
  });

  Color get _accent {
    switch (phase) {
      case _TimelinePhase.done:
      case _TimelinePhase.active:
        return AppColors.success;
      case _TimelinePhase.upcoming:
        return AppColors.warning;
      case _TimelinePhase.pending:
        return Colors.white38;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(
          phase == _TimelinePhase.active ? 0.18 : 0.1,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: phase == _TimelinePhase.active
              ? AppColors.success.withOpacity(0.65)
              : Colors.white.withOpacity(0.12),
          width: phase == _TimelinePhase.active ? 1.5 : 1,
        ),
        boxShadow: showBeam
            ? [
                BoxShadow(
                  color: AppColors.success.withOpacity(0.35),
                  blurRadius: 16,
                  spreadRadius: 0,
                  offset: const Offset(0, 8),
                ),
              ]
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: _accent, size: 22),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.95),
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Expanded(
            child: Text(
              blurb,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.white.withOpacity(0.65),
                fontSize: 10,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DeadlineStripCard extends StatelessWidget {
  final String label;
  final String date;
  final int daysLeft;
  final Color accent;

  const _DeadlineStripCard({
    required this.label,
    required this.date,
    required this.daysLeft,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    final overdue = daysLeft < 0;
    final badgeText = overdue ? 'Overdue' : '${daysLeft.clamp(0, 9999)} days';

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.divider),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: SizedBox(
        width: 190,
        child: Stack(
          children: [
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: Container(
                height: 4,
                decoration: BoxDecoration(
                  color: accent.withOpacity(0.95),
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(18),
                    topRight: Radius.circular(18),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: accent.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: accent.withOpacity(0.25)),
                    ),
                    child: Icon(
                      Icons.calendar_month_rounded,
                      color: accent,
                      size: 22,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                      color: AppColors.textPrimary,
                      height: 1.25,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    date,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: accent.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      badgeText,
                      style: TextStyle(
                        color: accent,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NotificationDashboardCard extends StatelessWidget {
  const _NotificationDashboardCard({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.warning.withOpacity(0.1),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.warning.withOpacity(0.3)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.notifications_off_rounded,
            color: AppColors.warning,
            size: 24,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Notifications are off',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Enable them in Profile to stay updated on tax deadlines.',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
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

class _DashboardBeginnerBanner extends StatelessWidget {
  const _DashboardBeginnerBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.bannerLavender,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.beginner.withOpacity(0.15)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: AppColors.beginner.withOpacity(0.12),
                  blurRadius: 8,
                ),
              ],
            ),
            child: const Icon(
              Icons.school_rounded,
              color: AppColors.beginner,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'New to taxes? No worries! 🎓',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                    color: AppColors.textPrimary,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  'Look for 💡 tips throughout the app – they explain everything in simple language.',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                    height: 1.45,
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

class _HomeTipsCarousel extends StatelessWidget {
  final PageController controller;

  const _HomeTipsCarousel({required this.controller});

  @override
  Widget build(BuildContext context) {
    final pages = [
      _HomeTipPage(
        bg: AppColors.tipBgYellow,
        border: const Color(0xFFF9E04C),
        tag: 'Step 1',
        icon: Icons.savings_rounded,
        iconColor: const Color(0xFFC27C00),
        title: 'Save Tax with 80C',
        body:
            'Invest ₹1.5L in PPF or ELSS to reduce your taxable income – no experience needed!',
      ),
      _HomeTipPage(
        bg: AppColors.tipBgTeal,
        border: AppColors.teal,
        tag: 'Step 2',
        icon: Icons.health_and_safety_rounded,
        iconColor: const Color(0xFF00796B),
        title: 'Health insurance',
        body:
            'Buy health insurance for yourself & parents – save up to ₹50,000 under 80D.',
      ),
      _HomeTipPage(
        bg: AppColors.tipBgPurple,
        border: const Color(0xFF7E57C2),
        tag: 'Step 3',
        icon: Icons.home_rounded,
        iconColor: const Color(0xFF5E35B1),
        title: 'Paying Rent?',
        body: 'Get HRA exemption if your company gives House Rent Allowance!',
      ),
      _HomeTipPage(
        bg: const Color(0xFFE0F2FE),
        border: const Color(0xFF60A5FA),
        tag: 'Step 4',
        icon: Icons.folder_open_rounded,
        iconColor: const Color(0xFF2563EB),
        title: 'Upload documents cleanly',
        body:
            'Use “Upload Docs” to store proofs (Form 16, rent receipts, 80D bills) so filing feels easy later.',
      ),
      _HomeTipPage(
        bg: const Color(0xFFF1F5F9),
        border: const Color(0xFF94A3B8),
        tag: 'Step 5',
        icon: Icons.calculate_rounded,
        iconColor: const Color(0xFF475569),
        title: 'Calculate before you file',
        body:
            'Open “Calc” to estimate your tax and avoid surprises while choosing deductions.',
      ),
      _HomeTipPage(
        bg: const Color(0xFFEFF6FF),
        border: const Color(0xFF3B82F6),
        tag: 'Step 6',
        icon: Icons.file_upload_rounded,
        iconColor: const Color(0xFF1D4ED8),
        title: 'File + e-verify',
        body:
            'After filing, complete e-verification right away to prevent delays in your return processing.',
      ),
      _HomeTipPage(
        bg: const Color(0xFFFFF7ED),
        border: const Color(0xFFFB923C),
        tag: 'Step 7',
        icon: Icons.history_edu_rounded,
        iconColor: const Color(0xFF9A3412),
        title: 'Track in History',
        body:
            'When processing is done, check updates in “History” and keep proofs for future notices.',
      ),
    ];

    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final page = (controller.hasClients && controller.page != null)
            ? controller.page!
            : controller.initialPage.toDouble();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => controller.previousPage(
                      duration: const Duration(milliseconds: 280),
                      curve: Curves.easeOutCubic,
                    ),
                    icon: const Icon(Icons.chevron_left_rounded, size: 28),
                    color: AppColors.textSecondary,
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.white,
                      side: const BorderSide(color: AppColors.divider),
                    ),
                  ),
                  const Expanded(
                    child: Text(
                      'Tax Tips for Beginners',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => controller.nextPage(
                      duration: const Duration(milliseconds: 280),
                      curve: Curves.easeOutCubic,
                    ),
                    icon: const Icon(Icons.chevron_right_rounded, size: 28),
                    color: AppColors.textSecondary,
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.white,
                      side: const BorderSide(color: AppColors.divider),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 200,
              child: PageView.builder(
                controller: controller,
                itemCount: pages.length,
                physics: const BouncingScrollPhysics(),
                itemBuilder: (_, i) {
                  final diff = (i - page).abs();
                  final scale = (1 - diff * 0.08).clamp(0.90, 1.0);
                  final opacity = (1 - diff * 0.22).clamp(0.55, 1.0);

                  return Padding(
                    padding: const EdgeInsets.only(left: 6, right: 6),
                    child: Center(
                      child: Opacity(
                        opacity: opacity,
                        child: Transform.scale(scale: scale, child: pages[i]),
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(pages.length, (i) {
                  final active = (i - page).abs() < 0.5;
                  return Container(
                    width: 8,
                    height: 8,
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: active
                          ? AppColors.teal
                          : AppColors.divider.withOpacity(0.9),
                    ),
                  );
                }),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _HomeTipPage extends StatelessWidget {
  final Color bg;
  final Color border;
  final String? tag;
  final IconData icon;
  final Color iconColor;
  final String title;
  final String body;

  const _HomeTipPage({
    required this.bg,
    required this.border,
    this.tag,
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.body,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [bg.withOpacity(0.98), bg.withOpacity(0.70)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: border.withOpacity(0.35)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: iconColor, size: 30),
              const Spacer(),
              if (tag != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: iconColor.withOpacity(0.10),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: iconColor.withOpacity(0.25)),
                  ),
                  child: Text(
                    tag!,
                    style: TextStyle(
                      color: iconColor,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
            ],
          ),
          const Spacer(),
          Text(
            title,
            style: TextStyle(
              color: iconColor,
              fontSize: 15,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            body,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── 2. CHAT SCREEN ───────────────────────────────────────────────────────────

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _controller = TextEditingController();
  final _scrollController = ScrollController();
  final _ragService = TaxRagService();

  bool _loadingHistory = true;
  bool _sending = false;
  List<Map<String, dynamic>> _messages = [];

  String _userId() => FirebaseAuth.instance.currentUser?.uid ?? 'guest';

  int get _customChunkCount =>
      TaxKnowledgeBase.chunks.where((c) => c.id.startsWith('pdf_')).length;

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadHistory() async {
    final userId = _userId();
    final history = await ChatHistoryRepository.loadMessages(userId: userId);

    if (!mounted) return;
    setState(() {
      _messages = history.isNotEmpty
          ? history
          : [
              {
                'role': 'bot',
                'text':
                    '👋 **Namaste! I\'m Gemini** — your friendly AI assistant here to help you with anything from tax and finance to general knowledge.\n\nI can help with:\n- **Income Tax** — slabs, deductions, old vs new regime\n- **ITR Filing** — which form, deadlines, documents needed\n- **General Knowledge** — Answer any question, just like Google Gemini!\n- **Capital Gains** — stocks, property, crypto tax\n- **GST & Business** — rates, filing, compliance\n\nWhat can I help you with today? 🚀',
                'ts': DateTime.now().toIso8601String(),
              },
            ];
      _loadingHistory = false;
    });

    // Scroll to bottom after first paint.
    Future.delayed(const Duration(milliseconds: 50), () {
      if (!mounted) return;
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
      }
    });
  }

  Future<void> _showSettingsDialog() async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.smart_toy_rounded, color: AppColors.navy),
            SizedBox(width: 8),
            Text('About Gemini'),
          ],
        ),
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Powered by',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
            ),
            SizedBox(height: 4),
            Text(
              'Google Gemini 2.0 Flash',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
            ),
            SizedBox(height: 12),
            Text(
              'This assistant remembers your entire conversation and uses it as context — just like Google Gemini. '
              'It can answer any type of question, while specialising in Indian Income Tax, GST, and personal finance.',
              style: TextStyle(fontSize: 13, height: 1.5),
            ),
            SizedBox(height: 12),
            Text(
              'Free API · No setup required · Works offline with fallback answers',
              style: TextStyle(
                fontSize: 11,
                color: AppColors.textSecondary,
                fontStyle: FontStyle.italic,
              ),
            ),
          ],
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(context),
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.navy),
            child: const Text('Got it', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Future<void> _openKnowledgeBase() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const PdfUploadScreen()),
    );
    if (!mounted) return;
    setState(() {});
  }

  Future<void> _sendMessage([String? presetText]) async {
    if (_sending) return;
    final text = (presetText ?? _controller.text).trim();
    if (text.isEmpty) return;

    final userId = _userId();
    final now = DateTime.now().toIso8601String();

    // Snapshot history BEFORE adding the new user message.
    // We send only real turns (no 'typing' placeholders) to the API.
    final historyForApi = _messages
        .where((m) => m['text'] != null && (m['text'] as String).isNotEmpty)
        .map((m) => {'role': m['role'] as String, 'text': m['text'] as String})
        .toList();

    setState(() {
      _sending = true;
      _messages.add({'role': 'user', 'text': text, 'ts': now});
      // Sentinel entry — rendered as animated typing indicator, not plain text.
      _messages.add({'role': 'bot', 'text': '__typing__', 'ts': now});
    });
    _controller.clear();

    _scrollToBottom();

    final botIndex = _messages.length - 1;
    List<TaxChunk> retrieved = const [];
    try {
      retrieved = await _ragService.retrieve(text, topK: 7);
      final context = _ragService.buildContext(retrieved);

      final llm = LlmChatService();

      // Convert history for the Gemini API
      final geminiHistory = historyForApi
          .map(
            (m) => ChatMessage(
              role: m['role'] == 'user' ? 'user' : 'model',
              text: m['text'] as String,
            ),
          )
          .toList();

      final answer = await llm.generateReply(
        history: geminiHistory,
        userMessage: text,
        ragContext: context,
      );

      final shouldUseGroundedFallback =
          answer.trim().isEmpty ||
          answer == "Sorry, I could not answer that." ||
          answer ==
              "I'm having trouble connecting to the AI. Please check your internet and try again." ||
          answer ==
              "The AI model is currently warming up. Please try again in a few seconds.";

      final finalAnswer = shouldUseGroundedFallback
          ? _ragService.fallbackAnswer(text, retrieved)
          : answer;
      final answerWithCitations = _appendSourceCitations(
        finalAnswer,
        retrieved,
      );

      if (!mounted) return;
      setState(() {
        _messages[botIndex] = {
          'role': 'bot',
          'text': answerWithCitations,
          'ts': DateTime.now().toIso8601String(),
        };
        _sending = false;
      });
      _scrollToBottom();
      await ChatHistoryRepository.saveMessages(
        userId: userId,
        messages: _messages.where((m) => m['text'] != '__typing__').toList(),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        final fallback = _ragService.fallbackAnswer(text, retrieved);
        _messages[botIndex] = {
          'role': 'bot',
          'text': _appendSourceCitations(fallback, retrieved),
          'ts': DateTime.now().toIso8601String(),
        };
        _sending = false;
      });
      await ChatHistoryRepository.saveMessages(
        userId: userId,
        messages: _messages.where((m) => m['text'] != '__typing__').toList(),
      );
    }
  }

  String _appendSourceCitations(String answer, List<TaxChunk> retrieved) {
    final citationNote = _ragService.buildSourceCitationNote(
      retrieved,
      maxSources: 4,
    );
    if (citationNote.isEmpty) return answer;

    final cleanedAnswer = answer.split('**Sources:**').first.trim();
    return '$cleanedAnswer\n\n$citationNote';
  }

  void _scrollToBottom() {
    Future.delayed(const Duration(milliseconds: 120), () {
      if (!mounted || !_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    });
  }

  Widget _buildChatTab() {
    if (_loadingHistory) {
      return const Center(child: CircularProgressIndicator());
    }

    return Column(
      children: [
        Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Tap to ask:',
                style: TextStyle(
                  fontSize: 11,
                  color: AppColors.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _SuggestedChip(
                      'Upload your tax PDF',
                      onTap: _openKnowledgeBase,
                    ),
                    _SuggestedChip(
                      'What is income tax? 🤔',
                      onTap: () {
                        _sendMessage('What is income tax?');
                      },
                    ),
                    _SuggestedChip(
                      'How do I save tax? 💰',
                      onTap: () {
                        _sendMessage('How do I save tax?');
                      },
                    ),
                    _SuggestedChip(
                      'New vs Old Regime',
                      onTap: () {
                        _sendMessage('New vs Old Tax Regime');
                      },
                    ),
                    _SuggestedChip(
                      'What is ITR?',
                      onTap: () {
                        _sendMessage('What is ITR?');
                      },
                    ),
                    _SuggestedChip(
                      'What is 80C?',
                      onTap: () {
                        _sendMessage('What is 80C?');
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 1, color: AppColors.divider),
        Expanded(
          child: ListView.builder(
            controller: _scrollController,
            padding: const EdgeInsets.all(16),
            itemCount: _messages.length,
            itemBuilder: (context, i) {
              final msg = _messages[i];
              final isUser = msg['role'] == 'user';
              final text = (msg['text'] ?? '').toString();
              return _ChatBubble(text: text, isUser: isUser);
            },
          ),
        ),
        SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: AppColors.divider)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: AppColors.divider),
                    ),
                    child: TextField(
                      controller: _controller,
                      decoration: const InputDecoration.collapsed(
                        hintText: 'Type your tax question here…',
                        hintStyle: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 14,
                        ),
                      ),
                      style: const TextStyle(
                        fontSize: 14,
                        color: AppColors.textPrimary,
                      ),
                      onSubmitted: (_) => _sendMessage(),
                      enabled: !_sending,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                GestureDetector(
                  onTap: () => _sendMessage(),
                  child: Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [AppColors.navy, Color(0xFF1B3B6F)],
                      ),
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.navy.withOpacity(0.35),
                          blurRadius: 8,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.send_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHistoryTab() {
    if (_loadingHistory) {
      return const Center(child: CircularProgressIndicator());
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Row(
            children: [
              const Expanded(
                child: Text(
                  'Saved chat history',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              TextButton(
                onPressed: () async {
                  final userId = _userId();
                  await ChatHistoryRepository.clear(userId: userId);
                  if (!mounted) return;
                  setState(() {
                    _messages = [
                      {
                        'role': 'bot',
                        'text': 'History cleared. Ask a new question anytime.',
                        'ts': DateTime.now().toIso8601String(),
                      },
                    ];
                  });
                },
                child: const Text('Clear'),
              ),
            ],
          ),
        ),
        const Divider(height: 1, color: AppColors.divider),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: _messages.length,
            itemBuilder: (context, i) {
              final msg = _messages[i];
              final isUser = msg['role'] == 'user';
              final text = (msg['text'] ?? '').toString();

              // Simple timestamp hint (keeps history more useful/engaging).
              final ts = msg['ts']?.toString();
              return Column(
                crossAxisAlignment: isUser
                    ? CrossAxisAlignment.end
                    : CrossAxisAlignment.start,
                children: [
                  if (ts != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text(
                        ts.substring(0, ts.length >= 16 ? 16 : ts.length),
                        style: TextStyle(
                          fontSize: 11,
                          color: AppColors.textSecondary.withOpacity(0.85),
                        ),
                      ),
                    ),
                  _ChatBubble(text: text, isUser: isUser),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: AppColors.surface,
        resizeToAvoidBottomInset: true,
        appBar: GradientAppBar(
          title: 'Tax Assistant',
          subtitle: 'Ask anything • $_customChunkCount uploaded PDF chunks',
          actions: [
            Container(
              width: 36,
              height: 36,
              margin: const EdgeInsets.only(right: 8),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.15),
                borderRadius: BorderRadius.circular(10),
              ),
              child: IconButton(
                padding: EdgeInsets.zero,
                icon: const Icon(
                  Icons.upload_file_rounded,
                  color: Colors.white,
                  size: 20,
                ),
                onPressed: _openKnowledgeBase,
              ),
            ),
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.15),
                borderRadius: BorderRadius.circular(10),
              ),
              child: IconButton(
                padding: EdgeInsets.zero,
                icon: const Icon(
                  Icons.settings_rounded,
                  color: Colors.white,
                  size: 20,
                ),
                onPressed: _showSettingsDialog,
              ),
            ),
          ],
        ),
        body: Column(
          children: [
            TabBar(
              tabs: const [
                Tab(text: 'Chat'),
                Tab(text: 'History'),
              ],
              indicatorColor: AppColors.teal,
              labelColor: AppColors.teal,
              unselectedLabelColor: AppColors.textSecondary,
              labelStyle: const TextStyle(fontWeight: FontWeight.w800),
            ),
            Expanded(
              child: TabBarView(
                children: [_buildChatTab(), _buildHistoryTab()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SuggestedChip extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  const _SuggestedChip(this.label, {this.onTap});
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: AppColors.navy.withOpacity(0.07),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.navy.withOpacity(0.15)),
        ),
        child: Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: AppColors.navy,
          ),
        ),
      ),
    );
  }
}

class _TypingIndicator extends StatefulWidget {
  const _TypingIndicator();
  @override
  State<_TypingIndicator> createState() => _TypingIndicatorState();
}

class _TypingIndicatorState extends State<_TypingIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [AppColors.navy, Color(0xFF1B3B6F)],
              ),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.smart_toy_rounded,
              color: Colors.white,
              size: 16,
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(18),
                topRight: Radius.circular(18),
                bottomRight: Radius.circular(18),
                bottomLeft: Radius.circular(4),
              ),
              border: Border.all(color: AppColors.divider),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.04),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: AnimatedBuilder(
              animation: _ctrl,
              builder: (_, __) => Row(
                mainAxisSize: MainAxisSize.min,
                children: List.generate(3, (i) {
                  // Each dot offset by a phase so they bounce in sequence.
                  final phase = ((_ctrl.value * 3) - i).clamp(0.0, 1.0);
                  final dy = -4.0 * (phase < 0.5 ? phase * 2 : (1 - phase) * 2);
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: Transform.translate(
                      offset: Offset(0, dy),
                      child: Container(
                        width: 7,
                        height: 7,
                        decoration: const BoxDecoration(
                          color: AppColors.textSecondary,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChatBubble extends StatelessWidget {
  final String text;
  final bool isUser;
  const _ChatBubble({required this.text, required this.isUser});

  @override
  Widget build(BuildContext context) {
    // Render the typing indicator for the sentinel value.
    if (!isUser && text == '__typing__') {
      return const _TypingIndicator();
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        mainAxisAlignment: isUser
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!isUser) ...[
            Container(
              width: 32,
              height: 32,
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [AppColors.navy, Color(0xFF1B3B6F)],
                ),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.smart_toy_rounded,
                color: Colors.white,
                size: 16,
              ),
            ),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: isUser ? AppColors.navy : Colors.white,
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(18),
                  topRight: const Radius.circular(18),
                  bottomLeft: Radius.circular(isUser ? 18 : 4),
                  bottomRight: Radius.circular(isUser ? 4 : 18),
                ),
                border: isUser ? null : Border.all(color: AppColors.divider),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.04),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: isUser
                  ? Text(
                      text,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        height: 1.5,
                      ),
                    )
                  : MarkdownBody(
                      data: text,
                      selectable: true,
                      onTapLink: (text, href, title) {
                        if (text.contains('GST Calculator')) {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const GSTCalculatorScreen(),
                            ),
                          );
                        } else if (text.contains('Tax Regime Comparator')) {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const IncomeTaxCalculatorScreen(),
                            ),
                          );
                        } else if (text.contains('Property Tax Tool')) {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) =>
                                  const PropertyTaxCalculatorScreen(),
                            ),
                          );
                        }
                      },
                      styleSheet: MarkdownStyleSheet(
                        p: const TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 14,
                          height: 1.5,
                        ),
                        strong: const TextStyle(
                          color: AppColors.navy,
                          fontWeight: FontWeight.w800,
                        ),
                        listBullet: const TextStyle(color: AppColors.teal),
                      ),
                    ),
            ),
          ),
          if (isUser) const SizedBox(width: 8),
        ],
      ),
    );
  }
}

// ─── 3. CALCULATORS SCREEN ────────────────────────────────────────────────────

class CalculatorsScreen extends StatelessWidget {
  const CalculatorsScreen({super.key});

  static const List<Map<String, Object>> _calculators = [
    {
      'title': 'Income Tax',
      'subtitle': 'See how much tax you pay — old & new Budget 2025 rules',
      'icon': Icons.account_balance_wallet_rounded,
      'color': Color(0xFF3B82F6),
      'type': 'income',
      'emoji': '💼',
    },
    {
      'title': 'GST Calculator',
      'subtitle': 'Find GST on any product or service you buy/sell',
      'icon': Icons.receipt_long_rounded,
      'color': Color(0xFFF59E0B),
      'type': 'gst',
      'emoji': '🛒',
    },
    {
      'title': 'Property Tax',
      'subtitle': 'Check municipal tax for your property',
      'icon': Icons.home_work_rounded,
      'color': Color(0xFF8B5CF6),
      'type': 'property',
      'emoji': '🏠',
    },
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: GradientAppBar(
        title: 'Tax Calculators',
        subtitle: 'Tap any calculator to get started',
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.beginner.withOpacity(0.07),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.beginner.withOpacity(0.2)),
              ),
              child: const Row(
                children: [
                  Icon(
                    Icons.school_rounded,
                    color: AppColors.beginner,
                    size: 20,
                  ),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Just enter your salary — the app will explain each step as you go. No prior knowledge needed! 🙌',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Expanded(
              child: ListView.separated(
                itemCount: _calculators.length,
                separatorBuilder: (_, __) => const SizedBox(height: 14),
                itemBuilder: (context, i) {
                  final calc = _calculators[i];
                  return _CalcCard(
                    title: calc['title'] as String,
                    subtitle: calc['subtitle'] as String,
                    icon: calc['icon'] as IconData,
                    color: calc['color'] as Color,
                    emoji: calc['emoji'] as String,
                    onTap: () =>
                        _openCalculator(context, calc['type'] as String),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _openCalculator(BuildContext context, String type) {
    Widget screen;
    switch (type) {
      case 'income':
        screen = const IncomeTaxCalculatorScreen();
        break;
      case 'gst':
        screen = const GSTCalculatorScreen();
        break;
      case 'property':
        screen = const PropertyTaxCalculatorScreen();
        break;
      default:
        return;
    }
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  }
}

class _CalcCard extends StatelessWidget {
  final String title, subtitle, emoji;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  const _CalcCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.emoji,
    required this.onTap,
  });
  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: color.withOpacity(0.2)),
          ),
          child: Row(
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: color.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Center(
                  child: Text(emoji, style: const TextStyle(fontSize: 28)),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: color.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.arrow_forward_rounded,
                  color: color,
                  size: 18,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// ─── CALCULATOR 1: INCOME TAX ─────────────────────────────────────────────────
// ═══════════════════════════════════════════════════════════════════════════════

class IncomeTaxCalculatorScreen extends StatefulWidget {
  const IncomeTaxCalculatorScreen({super.key});
  @override
  State<IncomeTaxCalculatorScreen> createState() =>
      _IncomeTaxCalculatorScreenState();
}

class _IncomeTaxCalculatorScreenState extends State<IncomeTaxCalculatorScreen> {
  final _incomeCtrl = TextEditingController();
  final _deductionCtrl = TextEditingController(text: '150000');
  final _hraCtrl = TextEditingController(text: '0');
  final _npsCtrl = TextEditingController(text: '0');
  double _oldTax = 0, _newTax = 0;
  bool _calculated = false;

  @override
  void dispose() {
    _incomeCtrl.dispose();
    _deductionCtrl.dispose();
    _hraCtrl.dispose();
    _npsCtrl.dispose();
    super.dispose();
  }

  double _calcOldRegime(double income) {
    final ded = min(double.tryParse(_deductionCtrl.text) ?? 0, 150000.0);
    final hra = double.tryParse(_hraCtrl.text) ?? 0;
    final nps = min(double.tryParse(_npsCtrl.text) ?? 0, 50000.0);
    final taxable = max(0.0, income - ded - nps - hra - 50000);
    double tax = taxable <= 250000
        ? 0
        : taxable <= 500000
        ? (taxable - 250000) * 0.05
        : taxable <= 1000000
        ? 12500 + (taxable - 500000) * 0.20
        : 112500 + (taxable - 1000000) * 0.30;
    if (taxable <= 500000) tax = 0;
    return tax * 1.04;
  }

  double _calcNewRegime(double income) {
    final taxable = max(0.0, income - 75000);
    double tax = taxable <= 400000
        ? 0
        : taxable <= 800000
        ? (taxable - 400000) * 0.05
        : taxable <= 1200000
        ? 20000 + (taxable - 800000) * 0.10
        : taxable <= 1600000
        ? 60000 + (taxable - 1200000) * 0.15
        : taxable <= 2000000
        ? 120000 + (taxable - 1600000) * 0.20
        : taxable <= 2400000
        ? 200000 + (taxable - 2000000) * 0.25
        : 300000 + (taxable - 2400000) * 0.30;
    if (taxable <= 1200000) tax = 0;
    return tax * 1.04;
  }

  void _calculate() {
    final income = double.tryParse(_incomeCtrl.text.replaceAll(',', ''));
    if (income == null || income <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a valid income amount')),
      );
      return;
    }
    setState(() {
      _oldTax = _calcOldRegime(income);
      _newTax = _calcNewRegime(income);
      _calculated = true;
    });
  }

  String _fmt(double v) {
    if (v >= 10000000) return '₹${(v / 10000000).toStringAsFixed(2)} Cr';
    if (v >= 100000) return '₹${(v / 100000).toStringAsFixed(2)} L';
    if (v >= 1000) return '₹${(v / 1000).toStringAsFixed(1)}K';
    return '₹${v.toStringAsFixed(0)}';
  }

  @override
  Widget build(BuildContext context) {
    final better = _newTax <= _oldTax ? 'New Regime' : 'Old Regime';
    final saving = (_oldTax - _newTax).abs();
    return Scaffold(
      backgroundColor: AppColors.surface,
      resizeToAvoidBottomInset: true,
      appBar: GradientAppBar(
        title: 'Income Tax Calculator',
        subtitle: 'Budget 2025 · New & Old Regime',
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _BeginnerTip(
              term: '💡 What is Income Tax?',
              plain:
                  'Income tax is the money you pay to the government from what you earn. The more you earn, the higher the percentage you pay.',
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.divider),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Your Details',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 16),
                  _field(
                    '💰 Annual Salary / Income (₹)',
                    _incomeCtrl,
                    'e.g. 800000 for ₹8 Lakh',
                  ),
                  const SizedBox(height: 14),
                  _field('📦 80C Savings (₹)', _deductionCtrl, 'Max ₹1,50,000'),
                  const SizedBox(height: 14),
                  _field(
                    '🏠 HRA Exemption (₹)',
                    _hraCtrl,
                    '0 if not applicable',
                  ),
                  const SizedBox(height: 14),
                  _field(
                    '🏦 NPS Extra Saving (₹)',
                    _npsCtrl,
                    'Max ₹50,000 under 80CCD(1B)',
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _calculate,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.navy,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: const Text(
                        'Calculate My Tax →',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (_calculated) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      AppColors.teal.withOpacity(0.15),
                      AppColors.teal.withOpacity(0.05),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.teal.withOpacity(0.35)),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: AppColors.teal.withOpacity(0.15),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.thumb_up_rounded,
                        color: AppColors.teal,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '$better saves you more! 🎉',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          Text(
                            'You save ${_fmt(saving)} by choosing $better',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _regimeCard(
                      'Old Regime',
                      _oldTax,
                      const Color(0xFF3B82F6),
                      _oldTax <= _newTax,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _regimeCard(
                      'New Regime\n(Budget 2025)',
                      _newTax,
                      AppColors.teal,
                      _newTax < _oldTax,
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 80),
          ],
        ),
      ),
    );
  }

  Widget _field(String label, TextEditingController ctrl, String hint) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: ctrl,
            keyboardType: TextInputType.number,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12,
              ),
              filled: true,
              fillColor: AppColors.surface,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: AppColors.divider),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: AppColors.divider),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: AppColors.navy, width: 1.5),
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 12,
              ),
            ),
          ),
        ],
      );

  Widget _regimeCard(
    String regime,
    double tax,
    Color color,
    bool isRecommended,
  ) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: isRecommended ? color.withOpacity(0.08) : Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(
        color: isRecommended ? color : AppColors.divider,
        width: isRecommended ? 2 : 1,
      ),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                regime,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
            if (isRecommended)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Text(
                  '✓ Best',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          _fmt(tax),
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w900,
            color: color,
          ),
        ),
        const SizedBox(height: 2),
        const Text(
          'Tax + 4% Cess',
          style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
        ),
      ],
    ),
  );
}

// ═══════════════════════════════════════════════════════════════════════════════
// ─── CALCULATOR 2: GST ────────────────────────────────────────────────────────
// ═══════════════════════════════════════════════════════════════════════════════

class GSTCalculatorScreen extends StatefulWidget {
  const GSTCalculatorScreen({super.key});
  @override
  State<GSTCalculatorScreen> createState() => _GSTCalculatorScreenState();
}

class _GSTCalculatorScreenState extends State<GSTCalculatorScreen> {
  final _amountCtrl = TextEditingController();
  String _calcType = 'Exclusive',
      _txnType = 'Intra-State',
      _selectedCategory = 'Standard Goods (18%)';
  double _gstRate = 18;
  bool _calculated = false;
  double _baseAmount = 0,
      _cgst = 0,
      _sgst = 0,
      _igst = 0,
      _totalGST = 0,
      _totalAmount = 0;

  static const List<Map<String, Object>> _categories = [
    {
      'name': 'Essential Food (Rice, Wheat, Milk)',
      'rate': 0.0,
      'eg': 'Fruits, Vegetables, Eggs',
      'emoji': '🍚',
    },
    {
      'name': 'Basic Food / Spices',
      'rate': 5.0,
      'eg': 'Sugar, Tea, Coffee',
      'emoji': '🌿',
    },
    {
      'name': 'Gold & Jewellery',
      'rate': 3.0,
      'eg': 'Gold bars, Diamonds',
      'emoji': '💍',
    },
    {
      'name': 'Clothes & Household Items',
      'rate': 12.0,
      'eg': 'Apparel >₹1000',
      'emoji': '👕',
    },
    {
      'name': 'Standard Goods (18%)',
      'rate': 18.0,
      'eg': 'Electronics, AC',
      'emoji': '📱',
    },
    {
      'name': 'Luxury & Sin Goods (28%)',
      'rate': 28.0,
      'eg': 'Cars, Tobacco',
      'emoji': '🚗',
    },
  ];

  void _calculate() {
    final amount = double.tryParse(_amountCtrl.text.replaceAll(',', ''));
    if (amount == null || amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a valid amount')),
      );
      return;
    }
    setState(() {
      _baseAmount = _calcType == 'Exclusive'
          ? amount
          : amount / (1 + _gstRate / 100);
      _totalGST = _calcType == 'Exclusive'
          ? amount * _gstRate / 100
          : amount - _baseAmount;
      _totalAmount = _calcType == 'Exclusive' ? amount + _totalGST : amount;
      if (_txnType == 'Intra-State') {
        _cgst = _totalGST / 2;
        _sgst = _totalGST / 2;
        _igst = 0;
      } else {
        _cgst = 0;
        _sgst = 0;
        _igst = _totalGST;
      }
      _calculated = true;
    });
  }

  String _fmt(double v) => '₹${v.toStringAsFixed(2)}';

  Widget _seg(
    List<String> opts,
    String sel,
    Function(String) fn,
    Color color,
  ) => Container(
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: AppColors.divider),
    ),
    child: Row(
      children: opts.map((o) {
        final isSel = o == sel;
        return Expanded(
          child: GestureDetector(
            onTap: () => fn(o),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              margin: const EdgeInsets.all(3),
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                color: isSel ? color : Colors.transparent,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                o,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: isSel ? Colors.white : AppColors.textSecondary,
                ),
              ),
            ),
          ),
        );
      }).toList(),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surface,
      resizeToAvoidBottomInset: true,
      appBar: GradientAppBar(
        title: 'GST Calculator',
        subtitle: 'Goods & Services Tax · India',
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            const _BeginnerTip(
              term: '💡 What is GST?',
              plain:
                  'GST is a tax added to the price of almost everything you buy in India. The rate depends on what you buy — food 0-5%, electronics 18%, luxury cars 28%.',
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.divider),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Category',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.divider),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: _selectedCategory,
                        isExpanded: true,
                        style: const TextStyle(
                          fontSize: 13,
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                        items: _categories
                            .map(
                              (c) => DropdownMenuItem<String>(
                                value: c['name'] as String,
                                child: Row(
                                  children: [
                                    Text(
                                      c['emoji'] as String,
                                      style: const TextStyle(fontSize: 16),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        c['name'] as String,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (v) {
                          if (v == null) return;
                          final cat = _categories.firstWhere(
                            (c) => c['name'] == v,
                          );
                          setState(() {
                            _selectedCategory = v;
                            _gstRate = cat['rate'] as double;
                            _calculated = false;
                          });
                        },
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const Text(
                        'GST Rate: ',
                        style: TextStyle(
                          fontSize: 13,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF59E0B).withOpacity(0.1),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          '${_gstRate.toStringAsFixed(0)}%',
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                            color: Color(0xFFF59E0B),
                          ),
                        ),
                      ),
                      if (_gstRate == 0) const SizedBox(width: 8),
                      if (_gstRate == 0)
                        const Text(
                          '🎉 No GST!',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.success,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.divider),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Enter Amount',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _amountCtrl,
                    keyboardType: TextInputType.number,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                    decoration: InputDecoration(
                      hintText: 'Enter amount',
                      prefixText: '₹ ',
                      filled: true,
                      fillColor: AppColors.surface,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: AppColors.divider),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: AppColors.divider),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(
                          color: Color(0xFFF59E0B),
                          width: 1.5,
                        ),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Amount Type',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _seg(
                    ['Exclusive', 'Inclusive'],
                    _calcType,
                    (v) => setState(() {
                      _calcType = v;
                      _calculated = false;
                    }),
                    const Color(0xFFF59E0B),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Transaction Type',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _seg(
                    ['Intra-State', 'Inter-State'],
                    _txnType,
                    (v) => setState(() {
                      _txnType = v;
                      _calculated = false;
                    }),
                    const Color(0xFFF59E0B),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _calculate,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFF59E0B),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: const Text(
                        'Calculate GST →',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (_calculated) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: const Color(0xFFF59E0B).withOpacity(0.4),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(
                          Icons.receipt_long_rounded,
                          color: Color(0xFFF59E0B),
                          size: 20,
                        ),
                        SizedBox(width: 8),
                        Text(
                          'GST Breakdown',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    _row('Price Before GST', _fmt(_baseAmount), false),
                    const Divider(height: 20, color: AppColors.divider),
                    if (_txnType == 'Intra-State') ...[
                      _row(
                        'CGST (${(_gstRate / 2).toStringAsFixed(1)}%)',
                        _fmt(_cgst),
                        false,
                      ),
                      const SizedBox(height: 8),
                      _row(
                        'SGST (${(_gstRate / 2).toStringAsFixed(1)}%)',
                        _fmt(_sgst),
                        false,
                      ),
                    ] else
                      _row(
                        'IGST (${_gstRate.toStringAsFixed(0)}%)',
                        _fmt(_igst),
                        false,
                      ),
                    const Divider(height: 20, color: AppColors.divider),
                    _row('Total GST', _fmt(_totalGST), false),
                    const SizedBox(height: 4),
                    _row('Final Price', _fmt(_totalAmount), true),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 80),
          ],
        ),
      ),
    );
  }

  Widget _row(String l, String v, bool h) => Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      Expanded(
        child: Text(
          l,
          style: TextStyle(
            fontSize: h ? 14 : 13,
            fontWeight: h ? FontWeight.w700 : FontWeight.w500,
            color: h ? AppColors.textPrimary : AppColors.textSecondary,
          ),
        ),
      ),
      Text(
        v,
        style: TextStyle(
          fontSize: h ? 17 : 13,
          fontWeight: FontWeight.w800,
          color: h ? const Color(0xFFF59E0B) : AppColors.textPrimary,
        ),
      ),
    ],
  );
}

// ─── CALCULATOR 3: PROPERTY TAX ───────────────────────────────────────────────

class PropertyTaxCalculatorScreen extends StatefulWidget {
  const PropertyTaxCalculatorScreen({super.key});
  @override
  State<PropertyTaxCalculatorScreen> createState() =>
      _PropertyTaxCalculatorScreenState();
}

class _PropertyTaxCalculatorScreenState
    extends State<PropertyTaxCalculatorScreen> {
  final _annualValueCtrl = TextEditingController();
  String _propertyType = 'Residential', _city = 'Mumbai';
  bool _calculated = false;
  double _municipalTax = 0;

  static const Map<String, double> _cityRates = {
    'Mumbai': 0.20,
    'Delhi': 0.12,
    'Bangalore': 0.11,
    'Hyderabad': 0.10,
    'Chennai': 0.09,
    'Pune': 0.14,
    'Ahmedabad': 0.08,
    'Kolkata': 0.10,
  };

  void _calc() {
    final v = double.tryParse(_annualValueCtrl.text.replaceAll(',', ''));
    if (v == null || v <= 0) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Enter valid annual value')));
      return;
    }
    setState(() {
      _municipalTax =
          v *
          (_cityRates[_city] ?? 0.10) *
          (_propertyType == 'Commercial' ? 1.5 : 1.0);
      _calculated = true;
    });
  }

  String _fmt(double v) {
    if (v >= 100000) return '₹${(v / 100000).toStringAsFixed(2)} L';
    return '₹${v.toStringAsFixed(0)}';
  }

  Widget _seg(
    List<String> opts,
    String sel,
    Function(String) fn,
    Color color,
  ) => Container(
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: AppColors.divider),
    ),
    child: Row(
      children: opts.map((o) {
        final isSel = o == sel;
        return Expanded(
          child: GestureDetector(
            onTap: () => fn(o),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              margin: const EdgeInsets.all(3),
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                color: isSel ? color : Colors.transparent,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                o,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: isSel ? Colors.white : AppColors.textSecondary,
                ),
              ),
            ),
          ),
        );
      }).toList(),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surface,
      resizeToAvoidBottomInset: true,
      appBar: GradientAppBar(
        title: 'Property Tax',
        subtitle: 'Annual Municipal Tax Calculator',
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            const _BeginnerTip(
              term: '💡 What is Municipal Tax?',
              plain:
                  'A yearly tax paid to your city (BMC, BBMP etc.) for owning a property — used for roads, drainage, garbage collection.',
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.divider),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Property Details',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Your City',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.divider),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: _city,
                        isExpanded: true,
                        style: const TextStyle(
                          fontSize: 14,
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                        items: _cityRates.keys
                            .map(
                              (c) => DropdownMenuItem<String>(
                                value: c,
                                child: Text(c),
                              ),
                            )
                            .toList(),
                        onChanged: (v) => setState(() {
                          _city = v!;
                          _calculated = false;
                        }),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Property Type',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _seg(
                    ['Residential', 'Commercial'],
                    _propertyType,
                    (v) => setState(() {
                      _propertyType = v;
                      _calculated = false;
                    }),
                    const Color(0xFF8B5CF6),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Annual Rateable Value (₹)',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    '= Monthly rent × 12',
                    style: TextStyle(
                      fontSize: 11,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _annualValueCtrl,
                    keyboardType: TextInputType.number,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                    decoration: InputDecoration(
                      hintText: 'e.g. 120000',
                      prefixText: '₹ ',
                      filled: true,
                      fillColor: AppColors.surface,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: AppColors.divider),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: AppColors.divider),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(
                          color: Color(0xFF8B5CF6),
                          width: 1.5,
                        ),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _calc,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF8B5CF6),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: const Text(
                        'Calculate Annual Tax →',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (_calculated) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      const Color(0xFF8B5CF6).withOpacity(0.12),
                      const Color(0xFF8B5CF6).withOpacity(0.04),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: const Color(0xFF8B5CF6).withOpacity(0.4),
                  ),
                ),
                child: Column(
                  children: [
                    const Text(
                      'Estimated Annual Property Tax',
                      style: TextStyle(
                        fontSize: 13,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _fmt(_municipalTax),
                      style: const TextStyle(
                        fontSize: 36,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF8B5CF6),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Per year · $_propertyType · $_city',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        Column(
                          children: [
                            Text(
                              _fmt(_municipalTax / 12),
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 16,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            const Text(
                              'Monthly',
                              style: TextStyle(
                                fontSize: 11,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                        Column(
                          children: [
                            Text(
                              _fmt(_municipalTax / 4),
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 16,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            const Text(
                              'Quarterly',
                              style: TextStyle(
                                fontSize: 11,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.6),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Text(
                        '⚠️ Estimate only. Contact your local municipal corporation for the official amount.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 11,
                          color: AppColors.textSecondary,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 80),
          ],
        ),
      ),
    );
  }
}

// ─── 5. PROFILE SCREEN ────────────────────────────────────────────────────────

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  UserProfile _profile = UserProfile();
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    final profile = await ProfileRepository.load();
    final firebaseUser = FirebaseAuth.instance.currentUser;
    if (profile.email.isEmpty && firebaseUser?.email != null) {
      await ProfileRepository.update({'email': firebaseUser!.email!});
      final updated = await ProfileRepository.load();
      if (mounted)
        setState(() {
          _profile = updated;
          _loading = false;
        });
    } else {
      if (mounted)
        setState(() {
          _profile = profile;
          _loading = false;
        });
    }
  }

  Future<void> _pickPhoto() async {
    final picker = ImagePicker();
    final picked = await showDialog<XFile?>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Select Photo'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.male_rounded, color: Colors.blue),
              title: const Text('Male Avatar'),
              onTap: () => Navigator.pop(ctx, XFile('assets/male_avatar.png')),
            ),
            ListTile(
              leading: const Icon(Icons.female_rounded, color: Colors.pink),
              title: const Text('Female Avatar'),
              onTap: () =>
                  Navigator.pop(ctx, XFile('assets/female_avatar.png')),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_rounded),
              title: const Text('Gallery'),
              onTap: () async {
                final img = await picker.pickImage(
                  source: ImageSource.gallery,
                  maxWidth: 512,
                  maxHeight: 512,
                  imageQuality: 85,
                );
                if (ctx.mounted) Navigator.pop(ctx, img);
              },
            ),
          ],
        ),
      ),
    );

    if (picked == null) return;
    final updated = await ProfileRepository.update({
      'profilePhotoPath': picked.path,
    });
    if (mounted) setState(() => _profile = updated);
  }

  // ── UPDATED: wires the toggle to SchemeNotificationService ───────────────
  Future<void> _toggleNotifications(bool value) async {
    // 1. Persist the preference first
    final updated = await ProfileRepository.update({
      'notificationsEnabled': value,
    });
    if (mounted) setState(() => _profile = updated);

    // 2. Act on the notification service (no-op on web)
    if (!kIsWeb) {
      if (value) {
        // Re-enable: schedule all scheme deadline notifications
        await SchemeNotificationService.scheduleAll();
      } else {
        // Disable: cancel every pending notification immediately
        await SchemeNotificationService.cancelAll();
      }
    }
  }

  Future<void> _logout() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'Log Out',
          style: TextStyle(
            fontWeight: FontWeight.w800,
            color: AppColors.textPrimary,
          ),
        ),
        content: const Text(
          'Are you sure you want to log out?',
          style: TextStyle(color: AppColors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text(
              'Cancel',
              style: TextStyle(color: AppColors.textSecondary),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'Log Out',
              style: TextStyle(
                color: AppColors.error,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
    if (confirm == true) {
      await ProfileRepository.clear();
      await AuthService().logout();
      if (mounted) {
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => const UserAuthScreen()),
          (route) => false,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading)
      return const Scaffold(body: Center(child: CircularProgressIndicator()));

    final bool isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0F172A) : AppColors.surface,
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [AppColors.navy, Color(0xFF1B3B6F)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.only(
                  bottomLeft: Radius.circular(32),
                  bottomRight: Radius.circular(32),
                ),
              ),
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
                  child: Column(
                    children: [
                      GestureDetector(
                        onTap: _pickPhoto,
                        child: Stack(
                          children: [
                            Container(
                              width: 100,
                              height: 100,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white,
                                  width: 3,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: AppColors.gold.withOpacity(0.35),
                                    blurRadius: 16,
                                    offset: const Offset(0, 6),
                                  ),
                                ],
                              ),
                              child: ClipOval(
                                child: (kIsWeb)
                                    ? Container(color: AppColors.gold)
                                    : (_profile.profilePhotoPath.startsWith(
                                        'assets/',
                                      ))
                                    ? Image.asset(
                                        _profile.profilePhotoPath,
                                        fit: BoxFit.cover,
                                        width: 100,
                                        height: 100,
                                      )
                                    : (_profile.profilePhotoPath.isNotEmpty &&
                                          File(
                                            _profile.profilePhotoPath,
                                          ).existsSync())
                                    ? Image.file(
                                        File(_profile.profilePhotoPath),
                                        fit: BoxFit.cover,
                                        width: 100,
                                        height: 100,
                                        errorBuilder: (ctx, err, stack) =>
                                            Container(color: AppColors.gold),
                                      )
                                    : Container(
                                        color: AppColors.gold.withOpacity(0.85),
                                        child: _profile.fullName.isNotEmpty
                                            ? Center(
                                                child: Text(
                                                  _profile.fullName
                                                      .substring(0, 1)
                                                      .toUpperCase(),
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 36,
                                                    fontWeight: FontWeight.w800,
                                                  ),
                                                ),
                                              )
                                            : const Icon(
                                                Icons.person_rounded,
                                                size: 50,
                                                color: Colors.white,
                                              ),
                                      ),
                              ),
                            ),
                            Positioned(
                              bottom: 0,
                              right: 0,
                              child: Container(
                                width: 30,
                                height: 30,
                                decoration: BoxDecoration(
                                  color: AppColors.teal,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: Colors.white,
                                    width: 2,
                                  ),
                                ),
                                child: const Icon(
                                  Icons.camera_alt_rounded,
                                  size: 15,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        _profile.fullName.isNotEmpty
                            ? _profile.fullName
                            : 'Tap to set name',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _profile.email.isNotEmpty
                            ? _profile.email
                            : 'No email set',
                        style: TextStyle(
                          color: Colors.white.withOpacity(0.6),
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 20),
                      /* Container(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                              color: Colors.white.withOpacity(0.15))),
                      child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            _stat('PAN',
                                _profile.pan.isNotEmpty ? _profile.pan : '—'),
                            _dividerLine(),
                            _stat('FY', _profile.financialYear),
                            _dividerLine(),
                            _stat('ITRs Filed', '${_profile.itrsFiledCount}'),
                          ]),
                    ), */
                    ],
                  ),
                ),
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 24, 16, 32),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _menuCard([
                    _MenuItem(
                      icon: Icons.badge_rounded,
                      iconColor: const Color(0xFF3B82F6),
                      title: 'Personal Details',
                      subtitle: 'Name, email, phone & gender',
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) =>
                              PersonalDetailsScreen(profile: _profile),
                        ),
                      ).then((_) => _loadProfile()),
                    ),
                    _MenuItem(
                      icon: Icons.dark_mode_rounded,
                      iconColor: Colors.deepPurple,
                      title: 'Theme',
                      subtitle: 'Switch between Dark & Light mode',
                      trailing: IconButton(
                        icon: Icon(
                          Theme.of(context).brightness == Brightness.dark
                              ? Icons.light_mode_rounded
                              : Icons.dark_mode_rounded,
                          color: AppColors.teal,
                        ),
                        onPressed: () {
                          // Access the onThemeToggle from TaxApp
                          (context.findAncestorWidgetOfExactType<TaxApp>()
                                  as TaxApp)
                              .onThemeToggle();
                        },
                      ),
                    ),
                  ]),
                  const SizedBox(height: 14),
                  _menuCard([
                    _MenuItem(
                      icon: Icons.notifications_rounded,
                      iconColor: AppColors.warning,
                      title: 'Notifications',
                      subtitle: 'Deadline alerts & reminders',
                      trailing: Switch(
                        value: _profile.notificationsEnabled,
                        onChanged: _toggleNotifications,
                        activeColor: AppColors.teal,
                        activeTrackColor: AppColors.teal.withOpacity(0.25),
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
                  ]),
                  const SizedBox(height: 24),
                  GestureDetector(
                    onTap: _logout,
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: AppColors.error.withOpacity(0.3),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.03),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.logout_rounded,
                            color: AppColors.error,
                            size: 20,
                          ),
                          SizedBox(width: 10),
                          Text(
                            'Log Out',
                            style: TextStyle(
                              color: AppColors.error,
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  /* GestureDetector(
                      onTap: () {
                        setState(() => _secretTapCount++);
                        if (_secretTapCount == 5) {
                          _secretTapCount = 0;
                          Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (_) =>
                                      const AdminLoginScreen()));
                        }
                      },
                      child: const Center(
                          child: Padding(
                              padding: EdgeInsets.all(16.0),
                              child: Text(
                                  'TaxEasy India · v2.5.1 · Budget 2025',
                                  style: TextStyle(
                                      fontSize: 11,
                                      color: AppColors.textSecondary)))),
                    ), */
                  const Center(
                    child: Padding(
                      padding: EdgeInsets.all(16.0),
                      child: Text(
                        'TaxEasy India · v2.5.1 · Budget 2025',
                        style: TextStyle(
                          fontSize: 11,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _stat(String label, String value) => Column(
    children: [
      Text(
        value,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 13,
          fontWeight: FontWeight.w800,
        ),
      ),
      const SizedBox(height: 3),
      Text(
        label,
        style: TextStyle(color: Colors.white.withOpacity(0.55), fontSize: 11),
      ),
    ],
  );

  Widget _dividerLine() =>
      Container(width: 1, height: 30, color: Colors.white.withOpacity(0.2));

  Widget _menuCard(List<_MenuItem> items) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.divider),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: items.asMap().entries.map((e) {
          final i = e.key;
          final item = e.value;
          final isLast = i == items.length - 1;
          return Column(
            children: [
              Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: item.onTap,
                  borderRadius: BorderRadius.vertical(
                    top: Radius.circular(i == 0 ? 16 : 0),
                    bottom: Radius.circular(isLast ? 16 : 0),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: item.iconColor.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            item.icon,
                            color: item.iconColor,
                            size: 21,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.title,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                item.subtitle,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        item.trailing ??
                            const Icon(
                              Icons.arrow_forward_ios_rounded,
                              size: 14,
                              color: AppColors.textSecondary,
                            ),
                      ],
                    ),
                  ),
                ),
              ),
              if (!isLast)
                const Divider(height: 1, indent: 72, color: AppColors.divider),
            ],
          );
        }).toList(),
      ),
    );
  }
}

class _MenuItem {
  final IconData icon;
  final Color iconColor;
  final String title, subtitle;
  final VoidCallback? onTap;
  final Widget? trailing;
  const _MenuItem({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    this.onTap,
    this.trailing,
  });
}

// ─── PERSONAL DETAILS SCREEN ──────────────────────────────────────────────────

class PersonalDetailsScreen extends StatefulWidget {
  final UserProfile profile;
  const PersonalDetailsScreen({super.key, required this.profile});
  @override
  State<PersonalDetailsScreen> createState() => _PersonalDetailsScreenState();
}

class _PersonalDetailsScreenState extends State<PersonalDetailsScreen> {
  late final TextEditingController _nameCtrl,
      _emailCtrl,
      _phoneCtrl;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.profile.fullName);
    _emailCtrl = TextEditingController(text: widget.profile.email);
    _phoneCtrl = TextEditingController(text: widget.profile.phone);
    _gender = widget.profile.gender;
  }

  String _gender = 'None';

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_nameCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Full name is required')));
      return;
    }
    setState(() => _saving = true);
    final avatarPath = _gender == 'Male'
        ? 'assets/male_avatar.png'
        : _gender == 'Female'
        ? 'assets/female_avatar.png'
        : widget.profile.profilePhotoPath;

    await ProfileRepository.update({
      'fullName': _nameCtrl.text.trim(),
      'email': _emailCtrl.text.trim(),
      'phone': _phoneCtrl.text.trim(),
      'gender': _gender,
      'profilePhotoPath': avatarPath,
    });
    if (mounted) {
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('✅ Details saved successfully'),
          backgroundColor: AppColors.success,
        ),
      );
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: GradientAppBar(
        title: 'Personal Details',
        subtitle: 'Your info is stored securely on device',
        actions: [
          GestureDetector(
            onTap: _saving ? null : _save,
            child: Container(
              margin: const EdgeInsets.only(right: 4),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.teal,
                borderRadius: BorderRadius.circular(10),
              ),
              child: _saving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text(
                      'Save',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _section('Basic Info', [
              _formField(
                'Full Name *',
                _nameCtrl,
                Icons.person_rounded,
                hint: 'e.g. Dnyaneshwari More',
              ),
              _formField(
                'Email Address',
                _emailCtrl,
                Icons.email_rounded,
                hint: 'your@email.com',
                inputType: TextInputType.emailAddress,
              ),
              _formField(
                'Mobile Number',
                _phoneCtrl,
                Icons.phone_rounded,
                hint: '10-digit mobile number',
                inputType: TextInputType.phone,
              ),
            ]),
            const SizedBox(height: 16),
            _section('Gender', [
              Row(
                children: [
                  _genderOption('Male', Icons.male_rounded, Colors.blue),
                  const SizedBox(width: 12),
                  _genderOption('Female', Icons.female_rounded, Colors.pink),
                ],
              ),
            ]),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.success.withOpacity(0.07),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.success.withOpacity(0.2)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.lock_rounded, color: AppColors.success, size: 18),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Your data is stored locally on this device only. No data is sent to any server.',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 80),
          ],
        ),
      ),
    );
  }

  Widget _section(String title, List<Widget> fields) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        title,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: AppColors.textSecondary,
          letterSpacing: 0.5,
        ),
      ),
      const SizedBox(height: 10),
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.divider),
        ),
        child: Column(
          children: fields
              .asMap()
              .entries
              .map(
                (e) => Padding(
                  padding: EdgeInsets.only(top: e.key > 0 ? 14 : 0),
                  child: e.value,
                ),
              )
              .toList(),
        ),
      ),
    ],
  );

  Widget _formField(
    String label,
    TextEditingController ctrl,
    IconData icon, {
    String? hint,
    TextInputType? inputType,
    TextCapitalization caps = TextCapitalization.words,
    int? maxLength,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: AppColors.textSecondary,
        ),
      ),
      const SizedBox(height: 6),
      TextField(
        controller: ctrl,
        keyboardType: inputType,
        textCapitalization: caps,
        maxLength: maxLength,
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: AppColors.textPrimary,
        ),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: const TextStyle(
            color: AppColors.textSecondary,
            fontSize: 13,
          ),
          prefixIcon: Icon(icon, color: AppColors.textSecondary, size: 18),
          filled: true,
          fillColor: AppColors.surface,
          counterText: '',
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: AppColors.divider),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: AppColors.divider),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: AppColors.navy, width: 1.5),
          ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 12,
          ),
        ),
      ),
    ],
  );

  Widget _genderOption(String label, IconData icon, Color color) {
    final isSelected = _gender == label;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _gender = label),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: isSelected ? color.withOpacity(0.1) : AppColors.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isSelected ? color : AppColors.divider,
              width: isSelected ? 2 : 1,
            ),
          ),
          child: Column(
            children: [
              Icon(icon, color: isSelected ? color : AppColors.textSecondary),
              const SizedBox(height: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  color: isSelected ? color : AppColors.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
