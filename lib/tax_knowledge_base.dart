import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

class TaxChunk {
  final String id;
  final String title;
  final List<String> keywords;
  final String content;

  const TaxChunk({
    required this.id,
    required this.title,
    required this.keywords,
    required this.content,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'keywords': keywords,
    'content': content,
  };

  factory TaxChunk.fromJson(Map<String, dynamic> json) => TaxChunk(
    id: json['id'],
    title: json['title'],
    keywords: List<String>.from(json['keywords']),
    content: json['content'],
  );
}

enum TaxChunkScope { global, personal }

/// Lightweight built-in knowledge base used for on-device "retrieval" (RAG-style).
class TaxKnowledgeBase {
  static const String _globalStorageKey = 'global_tax_chunks';
  static const String _personalStorageKey = 'personal_tax_chunks';
  static final FirebaseFirestore _db = FirebaseFirestore.instance;
  static final FirebaseAuth _auth = FirebaseAuth.instance;
  static final List<TaxChunk> _globalChunks = [];
  static final List<TaxChunk> _personalChunks = [];

  static List<TaxChunk> get chunks => [
    ..._builtInChunks,
    ..._globalChunks,
    ..._personalChunks,
    TaxChunk(
      id: 'tax_app_info',
      title: 'About TaxApp',
      keywords: [
        'taxapp',
        'features',
        'calculator',
        'gst',
        'regime',
        'property tax',
        'app',
        'guide',
      ],
      content:
          'TaxApp is your comprehensive financial companion. Key features include: '
          '(1) GST Calculator for quick tax calculations, '
          '(2) Tax Regime Comparator to help you choose between Old and New regimes, '
          '(3) Property Tax Tool for municipal dues, '
          '(4) Gemini AI Assistant for tax queries, and '
          '(5) PDF Document Upload to personalize your tax advice. '
          'You can access these tools from the main dashboard or by asking Gemini.',
    ),
  ];

  static Future<void> init() async {
    await _loadLocalChunks();

    try {
      final globalSnapshot = await _db
          .collection('knowledge_base')
          .doc('global')
          .collection('pdf_chunks')
          .get();

      final globalRemoteChunks = globalSnapshot.docs
          .map((doc) {
            final data = doc.data();
            return TaxChunk.fromJson({
              'id': data['id'] ?? doc.id,
              'title': data['title'] ?? '',
              'keywords': data['keywords'] ?? const <String>[],
              'content': data['content'] ?? '',
            });
          })
          .where((chunk) => chunk.id.isNotEmpty && chunk.content.isNotEmpty)
          .toList(growable: false);

      if (globalRemoteChunks.isNotEmpty) {
        _globalChunks
          ..clear()
          ..addAll(globalRemoteChunks);
      }
    } catch (_) {
      // Keep local global cache if remote read fails.
    }

    final user = _auth.currentUser;
    if (user != null) {
      try {
        final snapshot = await _db
            .collection('users')
            .doc(user.uid)
            .collection('pdf_chunks')
            .get();

        final remoteChunks = snapshot.docs
            .map((doc) {
              final data = doc.data();
              return TaxChunk.fromJson({
                'id': data['id'] ?? doc.id,
                'title': data['title'] ?? '',
                'keywords': data['keywords'] ?? const <String>[],
                'content': data['content'] ?? '',
              });
            })
            .where((chunk) => chunk.id.isNotEmpty && chunk.content.isNotEmpty)
            .toList(growable: false);

        if (remoteChunks.isNotEmpty) {
          _personalChunks
            ..clear()
            ..addAll(remoteChunks);
        }
      } catch (_) {
        // Keep local personal cache if remote read fails.
      }
    }

    await _persistLocal();
  }

  static Future<void> addChunk(
    TaxChunk chunk, {
    TaxChunkScope scope = TaxChunkScope.personal,
  }) async {
    final targetList = scope == TaxChunkScope.global
        ? _globalChunks
        : _personalChunks;

    final idx = targetList.indexWhere((c) => c.id == chunk.id);
    if (idx >= 0) {
      targetList[idx] = chunk;
    } else {
      targetList.add(chunk);
    }

    await _persistLocal();
    await _persistRemoteChunk(chunk, scope: scope);
  }

  static Future<void> _loadLocalChunks() async {
    final prefs = await SharedPreferences.getInstance();
    final globalStored = prefs.getStringList(_globalStorageKey);
    final personalStored = prefs.getStringList(_personalStorageKey);

    _globalChunks
      ..clear()
      ..addAll(_decodeChunkList(globalStored));

    _personalChunks
      ..clear()
      ..addAll(_decodeChunkList(personalStored));
  }

  static Future<void> _persistLocal() async {
    final prefs = await SharedPreferences.getInstance();
    final globalEncoded = _globalChunks
        .map((c) => jsonEncode(c.toJson()))
        .toList(growable: false);
    final personalEncoded = _personalChunks
        .map((c) => jsonEncode(c.toJson()))
        .toList(growable: false);

    await prefs.setStringList(_globalStorageKey, globalEncoded);
    await prefs.setStringList(_personalStorageKey, personalEncoded);
  }

  static Future<void> _persistRemoteChunk(
    TaxChunk chunk, {
    required TaxChunkScope scope,
  }) async {
    final payload = {
      ...chunk.toJson(),
      'scope': scope.name,
      'updatedAt': FieldValue.serverTimestamp(),
    };

    if (scope == TaxChunkScope.global) {
      await _db
          .collection('knowledge_base')
          .doc('global')
          .collection('pdf_chunks')
          .doc(chunk.id)
          .set(payload, SetOptions(merge: true));
      return;
    }

    final user = _auth.currentUser;
    if (user == null) return;

    await _db
        .collection('users')
        .doc(user.uid)
        .collection('pdf_chunks')
        .doc(chunk.id)
        .set(payload, SetOptions(merge: true));
  }

  static List<TaxChunk> _decodeChunkList(List<String>? stored) {
    if (stored == null || stored.isEmpty) return const [];
    return stored
        .map((s) => TaxChunk.fromJson(jsonDecode(s) as Map<String, dynamic>))
        .toList(growable: false);
  }

  static List<TaxChunk> get _builtInChunks => const [
    TaxChunk(
      id: 'itr_basics',
      title: 'What is ITR (Income Tax Return)?',
      keywords: [
        'itr',
        'return',
        'income tax return',
        'file',
        'filing',
        'e-filing',
      ],
      content:
          'ITR (Income Tax Return) is the form you submit to the Income Tax Department declaring your income and taxes. In India, most taxpayers file via the official e-filing portal. After filing, you typically complete e-verification (through Aadhaar OTP/NetBanking/demat account etc., subject to eligibility). If you miss deadlines, you may have to file late/revised returns where allowed.',
    ),
    TaxChunk(
      id: 'tax_regimes',
      title: 'Old vs New Tax Regime (high-level)',
      keywords: [
        'old regime',
        'new regime',
        'tax slabs',
        'regime',
        'budget',
        'choose',
      ],
      content:
          'India broadly supports an Old and New tax regime approach. The New regime typically offers lower rates but fewer deductions/exemptions. The Old regime often keeps more deductions/exemptions. The best choice depends on your income type, deductions (like 80C/80D), and exemptions. A calculator can help compare, but eligibility rules change by year.',
    ),
    TaxChunk(
      id: '80c_overview',
      title: 'Section 80C: Deductions overview',
      keywords: [
        '80c',
        'deduction',
        'ppf',
        'elss',
        'life insurance',
        'fd',
        'invest',
      ],
      content:
          'Section 80C offers deductions on eligible investments and payments (commonly: PPF, ELSS mutual funds, life insurance premium, certain payments). Many of these instruments are often used to reduce taxable income. There are eligibility and lock-in rules for some products, so verify limits and suitability before investing.',
    ),
    TaxChunk(
      id: '80d_overview',
      title: 'Section 80D: Health insurance',
      keywords: [
        '80d',
        'health insurance',
        'medical',
        'premium',
        'parents',
        'deduction',
      ],
      content:
          'Section 80D provides deductions for payments/ premiums for health insurance. You may be eligible for different deduction limits depending on who is insured (self/family/parents) and age. Keep policy documents and premium/payment proofs ready for verification.',
    ),
    TaxChunk(
      id: 'hra_overview',
      title: 'HRA exemption basics',
      keywords: [
        'hra',
        'house rent',
        'rent',
        'landlord',
        'exemption',
        'hra deduction',
      ],
      content:
          'HRA exemption can apply when you receive HRA as part of salary and you live in a rented home. The exemption is computed based on salary, actual rent paid, and city classification, subject to conditions. Maintain rent receipts and landlord PAN/Aadhaar details as applicable.',
    ),
    TaxChunk(
      id: 'tds_basics',
      title: 'TDS/TCS: What it means for you',
      keywords: [
        'tds',
        'tcs',
        'withholding',
        'tax deducted',
        'credit',
        'refund',
      ],
      content:
          'TDS/TCS are taxes withheld by the payer at the source. You get credit for TDS/TCS while filing your ITR (depending on matching). Mismatch can delay refunds. Many taxpayers benefit from reviewing Form 26AS/26Q equivalents and ensuring your employer/bank details are correct.',
    ),
    TaxChunk(
      id: 'capital_gains',
      title: 'Capital gains (stocks/property) — overview',
      keywords: [
        'capital gains',
        'shares',
        'equity',
        'mutual funds',
        'property',
        'sell',
        'stcg',
        'ltcg',
      ],
      content:
          'When you sell assets (like shares or property), the profit can be taxed as capital gains. Tax treatment depends on asset type and holding period (short-term vs long-term). Different rules/conditions may apply for different asset classes. Keep purchase/sale dates and transaction proofs.',
    ),
    TaxChunk(
      id: 'interest_income',
      title: 'Interest income and tax',
      keywords: ['interest', 'FD', 'savings', 'bank interest', 'income'],
      content:
          'Interest earned from banks/FDS is generally taxable unless a specific exemption applies. Report interest income accurately based on Form/statement values. Consider whether TDS has been deducted so you can claim credits.',
    ),
    TaxChunk(
      id: 'refunds',
      title: 'Refund vs. tax due',
      keywords: ['refund', 'tax due', 'balance tax', 'amount', 'processed'],
      content:
          'After computing your total tax liability and accounting for TDS/TCS/advance tax, you may owe additional tax or receive a refund. Processing and e-verification affect timeline. Keep an eye on updates in your tax portal and claim refunds only after verifying correctness.',
    ),
    TaxChunk(
      id: 'e_verification',
      title: 'E-verification after filing',
      keywords: [
        'e-verification',
        'verify',
        'after filing',
        'aadhaar otp',
        'netbanking',
      ],
      content:
          'Once you file your ITR, you typically need to e-verify it to complete the filing process (mandatory for most returns). Choose the supported verification method and follow prompts. E-verification status helps confirm your return is eligible for processing.',
    ),
    TaxChunk(
      id: 'invest_80c',
      title: 'How to use investments for deductions',
      keywords: ['invest', '80c', 'ppf', 'elss', 'tax saving', 'planning'],
      content:
          'When planning investments for tax benefits, consider: (1) deduction eligibility, (2) lock-in/tenure, (3) suitability to your goals and risk tolerance, and (4) the actual tax impact based on your income and regime. Use calculators to estimate and then invest for long-term value, not only deductions.',
    ),
    TaxChunk(
      id: 'sip_mfs',
      title: 'SIP / Mutual funds basics',
      keywords: [
        'sip',
        'mutual fund',
        'mf',
        'equity',
        'debt',
        'nav',
        'investment',
      ],
      content:
          'SIP (Systematic Investment Plan) is a disciplined way to invest in mutual funds (often equity or hybrid). Returns depend on market performance and holding period. Tax rules vary by fund type and when you redeem units. Keep your statement of holdings/redemptions for accurate reporting.',
    ),
    TaxChunk(
      id: 'nps',
      title: 'NPS overview (conceptual)',
      keywords: ['nps', 'pension', 'deduction', '80ccd', 'retirement'],
      content:
          'NPS is a retirement-focused savings scheme. Some contributions may qualify for deductions depending on the applicable section and rules for that year. Consider it primarily for long-term retirement goals and review withdrawal/lock-in conditions.',
    ),
    TaxChunk(
      id: 'budget_vs_year',
      title: 'Tax rules change by year',
      keywords: ['budget', 'year', 'changes', 'updated', 'rules'],
      content:
          'Tax rules, deduction limits, and eligibility can change over time. Always verify the latest rules for the financial year you are filing for. If your question depends on the year, mention the year in your question so the assistant can respond accordingly.',
    ),
    TaxChunk(
      id: 'proofs',
      title: 'Keep documents for verification/audit',
      keywords: ['proof', 'documents', 'receipts', 'audit', 'notices'],
      content:
          'Keep supporting documents for deductions/exemptions (policy documents, premium receipts, rent receipts, investment statements, AIS/TIS or relevant forms where applicable). In case of queries/notices, you need these proofs to substantiate your entries.',
    ),
    TaxChunk(
      id: 'deduction_vs_exemption',
      title: 'Deduction vs exemption (simple)',
      keywords: ['deduction', 'exemption', 'difference', 'tax benefit'],
      content:
          'In simple terms, deductions reduce taxable income, while exemptions may reduce specific types of income from tax depending on conditions. The exact computation differs by section and rule. If you tell me which section or benefit you mean, I can explain the mechanics more clearly.',
    ),
    TaxChunk(
      id: 'tds_mismatch',
      title: 'Handling TDS/TCS mismatches',
      keywords: ['mismatch', '26as', 'tds', 'credit', 'refund delay'],
      content:
          'If your TDS/TCS credits do not match your records, refunds can be delayed. Common steps include verifying employer/bank statements, checking correct PAN, and ensuring data is updated on the portal. If needed, you may raise correction requests per the portal process.',
    ),
    TaxChunk(
      id: 'advance_tax',
      title: 'Advance tax (when relevant)',
      keywords: ['advance tax', 'pay', 'installments', 'q4', 'due'],
      content:
          'Advance tax is tax paid in installments during the year when your tax liability is significant. Installment due dates depend on the year’s schedule. If you expect income without TDS (or higher income), advance tax may be relevant.',
    ),
    TaxChunk(
      id: 'tax_audit',
      title: 'Tax audit — concept',
      keywords: [
        'tax audit',
        'audit',
        'if applicable',
        'turnover',
        'professionals',
      ],
      content:
          'A tax audit is generally required when certain turnover/professional criteria are met. If your business/profession is covered, you may need to file audit-related forms and comply with reporting timelines. Eligibility depends on your category and year.',
    ),
    TaxChunk(
      id: 'interest_deductions',
      title: 'Interest deductions (example categories)',
      keywords: ['interest deduction', 'loan', 'house loan', 'deduction'],
      content:
          'Some loans and interest categories can qualify for deductions under certain sections. The eligibility depends on ownership, construction/repayment status, and rules for that year. If you share your loan type and year, I can outline what to check.',
    ),
    TaxChunk(
      id: 'basic_finance',
      title: 'Investment basics: risk and horizon',
      keywords: [
        'investment',
        'risk',
        'return',
        'horizon',
        'sip',
        'asset allocation',
      ],
      content:
          'For financial planning, match investments to your time horizon: short-term goals often prefer lower volatility, while long-term goals can tolerate market volatility. Diversification and regular review help manage risk.',
    ),
    TaxChunk(
      id: 'emergency_fund',
      title: 'Emergency fund (concept)',
      keywords: ['emergency fund', 'liquidity', 'savings', 'safety'],
      content:
          'A common practice is to build an emergency fund before aggressive investing. This helps you avoid selling investments at a loss during unexpected expenses.',
    ),
    TaxChunk(
      id: 'insurance',
      title: 'Insurance before investing',
      keywords: ['insurance', 'term insurance', 'life', 'health', 'risk'],
      content:
          'Before focusing on returns, ensure you have adequate health and (where relevant) life coverage. Insurance reduces financial risk and supports stable long-term investing.',
    ),
    TaxChunk(
      id: 'capital_losses',
      title: 'Capital losses (high-level)',
      keywords: ['capital loss', 'set off', 'carry forward'],
      content:
          'Capital losses may be set off against capital gains subject to rules and holding periods, and some losses can be carried forward. Exact treatment depends on the asset class and year.',
    ),
    TaxChunk(
      id: 'budget_2026_penalties',
      title: 'Union Budget 2026: Non-compliance Fees',
      keywords: ['penalty', 'fee', 'tax audit', 'sft', 'compliance'],
      content:
          'Union Budget 2026-27 converted various penalties into fees: Non-filing of tax audit report (INR 75k - 150k), Non-filing of Transfer Pricing Certificate (INR 50k - 100k), and SFT defaults (INR 200 - 1,000 per day). DRC now has power to waive these penalties.',
    ),
    TaxChunk(
      id: 'budget_2026_prosecution',
      title: 'Union Budget 2026: Decriminalization',
      keywords: ['prosecution', 'imprisonment', 'decriminalize', 'evasion'],
      content:
          'Budget 2026 rationalized prosecution: replaced rigorous with simple imprisonment, capped max term at 2 years for most offenses, and removed imprisonment for tax evasion up to INR 10 lakhs. Minor offenses are fully decriminalized to ease compliance.',
    ),
    TaxChunk(
      id: 'tds_rates_2026',
      title: 'TDS Rates for FY 2026-27',
      keywords: [
        'tds',
        'rates',
        '2026',
        'salary',
        'interest',
        'rent',
        'contractor',
      ],
      content:
          'Key TDS rates for 2026-27: Salary (Slab rate), Premature EPF withdrawal (10% > 50k), Interest on securities (10% > 10k), Dividend (10% > 10k), Lottery/Online games (30%), Contractors (1% Ind/HUF, 2% others), Insurance Commission (2%), Rent (2% P&M, 10% L&B > 50k pm), Professional fees (10%), Virtual Digital Assets/Crypto (1%).',
    ),
    TaxChunk(
      id: 'tcs_rates_2026',
      title: 'TCS Rates for FY 2026-27',
      keywords: ['tcs', 'rates', '2026', 'liquor', 'scrap', 'luxury', 'lrs'],
      content:
          'Key TCS rates for 2026-27: Alcoholic liquor (2%), Scrap (2%), Minerals (2%), Motor vehicles (1% > 10L), Specified luxury goods (1% > 10L), LRS for Education/Medical (2% > 10L), LRS Others (20% > 10L), Overseas tour packages (2% flat).',
    ),
    TaxChunk(
      id: 'budget_2026_property',
      title: 'Budget 2026: Property & PAN updates',
      keywords: ['property', 'pan', 'stock-in-trade', 'transactions'],
      content:
          'Budget 2026: Stock-in-trade property value is Nil for 2 years after completion. PAN quoting requirements expanded to all transactions likely to exceed INR 5 lakhs in a tax year, not just business ones.',
    ),
  ];
}
