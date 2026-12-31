import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kwanpay_app/core/models/person.dart';
import 'package:kwanpay_app/core/models/transaction_model.dart';
import 'package:kwanpay_app/core/providers/cedi_rate_provider.dart';
import 'package:kwanpay_app/core/providers/test_dollars_provider.dart';
import 'package:kwanpay_app/core/providers/wallet_dashboard_provider.dart';
import 'package:kwanpay_app/core/services/people_service.dart';
import 'package:kwanpay_app/core/theme/app_theme.dart';
import 'package:kwanpay_app/features/notifications/notifications_provider.dart';

const lily = Person(tag: 'lily28', name: 'Lily Mensah');

/// A pretend server that remembers what it was asked to do.
class FakePeople implements PeopleService {
  String? tag;
  final List<Person> known;
  final List<MoneyRequest> waiting;

  /// What each send answers, in order: a [SendResult] or something to throw.
  final List<Object> answers;

  final sentReferences = <String>[];
  final sentRequests = <String?>[];
  final asked = <(String, double, String?)>[];
  final closed = <String>[];

  FakePeople({this.tag = 'ama', this.known = const [lily], this.waiting = const [], List<Object>? answers})
    : answers = answers ?? [SendResult.sent];

  @override
  Future<String?> myTag() async => tag;

  @override
  Future<String> setTag(String value) async => tag = value;

  @override
  Future<Person?> find(String tag) async => known.where((p) => p.tag == tag).firstOrNull;

  @override
  Future<List<Person>> recent() async => known;

  @override
  Future<List<MoneyRequest>> requests() async => waiting.where((r) => !closed.contains(r.id)).toList();

  @override
  Future<void> ask({required String tag, required double amount, String? note}) async => asked.add((tag, amount, note));

  @override
  Future<void> closeRequest(String id) async => closed.add(id);

  @override
  Future<SendResult> send({
    required String tag,
    required double amount,
    required String reference,
    String? note,
    String? requestId,
  }) async {
    final answer = answers[sentReferences.length.clamp(0, answers.length - 1)];
    sentReferences.add(reference);
    sentRequests.add(requestId);
    if (answer is SendResult) return answer;
    throw answer;
  }
}

class FakeDashboard extends StateNotifier<WalletDashboardState> implements WalletDashboardNotifier {
  FakeDashboard(List<TransactionModel> transactions)
    : super(WalletDashboardState(loading: false, transactions: transactions));

  @override
  Future<void> refresh() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget app(
  Widget home, {
  FakePeople? people,
  Future<double?> Function()? balance,
  List<TransactionModel> transactions = const [],
  List<Override> overrides = const [],
}) => ProviderScope(
  overrides: [
    peopleServiceProvider.overrideWithValue(people ?? FakePeople()),
    testDollarsProvider.overrideWith((ref) => balance == null ? Future.value(45.0) : balance()),
    cediRateProvider.overrideWith((ref) async => 12.0),
    notificationsProvider.overrideWith((ref) async => []),
    walletDashboardProvider.overrideWith((ref) => FakeDashboard(transactions)),
    ...overrides,
  ],
  child: MaterialApp(theme: AppTheme.lightTheme, debugShowCheckedModeBanner: false, home: home),
);

TransactionModel transfer({required bool incoming, String status = 'Completed'}) => TransactionModel(
  id: incoming ? 'in' : 'out',
  type: incoming ? 'Receive' : 'Send',
  amount: incoming ? 12.5 : 2.5,
  currency: 'USDC',
  status: status,
  description: incoming ? 'Kofi Boateng · @kofi · Lunch' : 'Lily Mensah · @lily28',
  createdAt: DateTime.now(),
  reference: incoming ? 'KWP-TXN-1-R' : 'KWP-TXN-2',
  provider: 'stellar_testnet',
  providerReference: 'a' * 64,
);

MoneyRequest request({bool incoming = true, String status = 'open'}) => MoneyRequest(
  id: 'req-1',
  incoming: incoming,
  person: lily,
  amount: 12.5,
  note: 'Lunch',
  status: status,
  createdAt: DateTime.now(),
);

TransactionModel payment() => TransactionModel(
  id: 'pay',
  type: 'Payment',
  amount: 5,
  currency: 'USDC',
  status: 'Completed',
  description: 'KwanPay Demo Café · Coffee',
  createdAt: DateTime.now(),
  reference: 'KWP-TXN-3',
  provider: 'stellar_testnet',
  providerReference: 'b' * 64,
);
