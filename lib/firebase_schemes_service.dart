import 'package:cloud_firestore/cloud_firestore.dart';

class SchemeModel {
  final String id;
  final String title;
  final String desc;
  final String tag;
  final String tagColorHex;
  final String iconCode;
  final String colorHex;
  final String tip;
  final String deadline;
  final bool isActive;

  const SchemeModel({
    required this.id,
    required this.title,
    required this.desc,
    required this.tag,
    required this.tagColorHex,
    required this.iconCode,
    required this.colorHex,
    required this.tip,
    required this.deadline,
    required this.isActive,
  });

  factory SchemeModel.fromMap(String id, Map<String, dynamic> map) {
    return SchemeModel(
      id: id,
      title: map['title'] ?? '',
      desc: map['desc'] ?? '',
      tag: map['tag'] ?? '',
      tagColorHex: map['tagColorHex'] ?? '0xFF10B981',
      iconCode: map['iconCode'] ?? '0xe88e',
      colorHex: map['colorHex'] ?? '0xFF3B82F6',
      tip: map['tip'] ?? '',
      deadline: map['deadline'] ?? '',
      isActive: map['isActive'] ?? true,
    );
  }

  int get daysUntilDeadline {
    if (deadline.isEmpty) return 999;
    try {
      final d = DateTime.parse(deadline);
      final today = DateTime(
          DateTime.now().year, DateTime.now().month, DateTime.now().day);
      final deadlineDay = DateTime(d.year, d.month, d.day);
      return deadlineDay.difference(today).inDays;
    } catch (_) {
      return 999;
    }
  }

  bool get isDeadlineSoon =>
      daysUntilDeadline >= 0 && daysUntilDeadline <= 7;

  bool get isOverdue => daysUntilDeadline < 0;

  String get friendlyDeadline {
    if (deadline.isEmpty) return '';
    try {
      final d = DateTime.parse(deadline);
      const m = [
        'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
        'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
      ];
      return '${d.day} ${m[d.month - 1]} ${d.year}';
    } catch (_) {
      return '';
    }
  }
}

class FirebaseSchemesService {
  // ── Firestore collection reference ────────────────────────────────────────
  static CollectionReference get _ref =>
      FirebaseFirestore.instance.collection('tax_schemes');

  /// Live stream of all active schemes, sorted by deadline proximity.
  static Stream<List<SchemeModel>> schemesStream() {
    return _ref
        .where('isActive', isEqualTo: true)
        .snapshots()
        .map((snapshot) {
      try {
        if (snapshot.docs.isEmpty) return _fallbackSchemes();

        final schemes = snapshot.docs
            .map((doc) => SchemeModel.fromMap(
                  doc.id,
                  doc.data() as Map<String, dynamic>,
                ))
            .toList()
          ..sort((a, b) =>
              a.daysUntilDeadline.compareTo(b.daysUntilDeadline));

        return schemes.isNotEmpty ? schemes : _fallbackSchemes();
      } catch (_) {
        return _fallbackSchemes();
      }
    }).handleError((_) {
      return _fallbackSchemes();
    });
  }

  // ── Deadline helper ───────────────────────────────────────────────────────
  static String get _fyDeadline {
    final now = DateTime.now();
    final thisYearMar31 = DateTime(now.year, 3, 31);
    if (now.isAfter(thisYearMar31)) {
      return '${now.year + 1}-03-31';
    }
    return '${now.year}-03-31';
  }

  // ── Fallback data (shown when Firestore is empty or offline) ─────────────
  static List<SchemeModel> _fallbackSchemes() => [
        SchemeModel(
          id: 'ppf',
          title: 'PPF – Public Provident Fund',
          desc: 'Lock-in 15 years | Up to ₹1.5L deduction under 80C',
          tag: 'Safe',
          tagColorHex: '0xFF3B82F6',
          iconCode: '0xe88e',
          colorHex: '0xFF3B82F6',
          tip: 'Government-backed with 7.1% tax-free returns + 80C saving!',
          deadline: '2026-12-15',
          isActive: true,
        ),
        SchemeModel(
          id: 'elss',
          title: 'ELSS Mutual Funds',
          desc: '3-year lock-in | Market-linked returns | 80C benefit',
          tag: 'Popular',
          tagColorHex: '0xFF10B981',
          iconCode: '0xe6e1',
          colorHex: '0xFF10B981',
          tip: 'Shortest lock-in among 80C options — just 3 years.',
          deadline: '2027-01-10',
          isActive: true,
        ),
        SchemeModel(
          id: 'nps',
          title: 'NPS – National Pension System',
          desc: 'Extra ₹50,000 deduction under 80CCD(1B)',
          tag: 'Recommended',
          tagColorHex: '0xFFF5A623',
          iconCode: '0xe7f0',
          colorHex: '0xFFF5A623',
          tip: 'Save ₹50K EXTRA beyond the ₹1.5L 80C limit.',
          deadline: '2026-11-20',
          isActive: true,
        ),
        SchemeModel(
          id: 'sukanya',
          title: 'Sukanya Samriddhi Yojana',
          desc: 'For girl child | 8.2% interest | Tax-free returns',
          tag: 'Government',
          tagColorHex: '0xFF8B5CF6',
          iconCode: '0xe7fc',
          colorHex: '0xFF8B5CF6',
          tip: 'Only for daughters below 10 years. 8.2% guaranteed interest!',
          deadline: '2027-03-05',
          isActive: true,
        ),
        SchemeModel(
          id: 'scss',
          title: 'Senior Citizen Savings Scheme',
          desc: '8.2% p.a. | Quarterly payout | 80C eligible',
          tag: '60+ Only',
          tagColorHex: '0xFF00C9A7',
          iconCode: '0xe7fb',
          colorHex: '0xFF00C9A7',
          tip: 'Best for retirees aged 60+. Quarterly interest credited directly.',
          deadline: '2026-10-18',
          isActive: true,
        ),
        SchemeModel(
          id: 'taxfd',
          title: 'Tax Saver Fixed Deposit',
          desc: '5-year lock-in | Fixed returns | 80C deduction',
          tag: 'Low Risk',
          tagColorHex: '0xFF0EA5E9',
          iconCode: '0xe897',
          colorHex: '0xFF0EA5E9',
          tip: 'Easiest option for beginners — open at any bank branch.',
          deadline: '2027-02-25',
          isActive: true,
        ),
        SchemeModel(
          id: 'health80d',
          title: 'Health Insurance – 80D',
          desc: 'Save up to ₹50,000 | Self + parents cover',
          tag: 'Must Have',
          tagColorHex: '0xFFEF4444',
          iconCode: '0xe3f3',
          colorHex: '0xFFEF4444',
          tip: '₹25K for self + ₹25K for senior citizen parents.',
          deadline: '2026-09-30',
          isActive: true,
        ),
      ];

  // ── Admin helper: seed Firestore with default schemes ─────────────────────
  static Future<void> seedDefaultSchemes() async {
    final schemes = _fallbackSchemes();
    final batch = FirebaseFirestore.instance.batch();
    for (final s in schemes) {
      final docRef = _ref.doc(s.id);
      batch.set(docRef, {
        'title': s.title,
        'desc': s.desc,
        'tag': s.tag,
        'tagColorHex': s.tagColorHex,
        'iconCode': s.iconCode,
        'colorHex': s.colorHex,
        'tip': s.tip,
        'deadline': s.deadline,
        'isActive': s.isActive,
      });
    }
    await batch.commit();
  }
}