import 'dart:convert';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:http/http.dart' as http;

/// Reads balances from Stellar's public Horizon API. Signing and sending
/// happen on KwanPay's server (DFNS), so the app only needs plain reads;
/// a direct request replaces the full Stellar SDK.
class StellarService {
  static final StellarService instance = StellarService._internal();

  StellarService._internal();

  factory StellarService() {
    return instance;
  }

  /// Swappable in tests.
  http.Client client = http.Client();

  String get network {
    return dotenv.env['STELLAR_NETWORK'] ?? 'testnet';
  }

  String get horizonUrl {
    return dotenv.env['STELLAR_HORIZON_URL'] ??
        'https://horizon-testnet.stellar.org';
  }

  bool get isTestnet {
    return network.toLowerCase() == 'testnet';
  }

  bool get isMainnet {
    return network.toLowerCase() == 'mainnet';
  }

  void validateConfiguration() {
    if (horizonUrl.isEmpty) {
      throw Exception(
        'Stellar Horizon URL is not configured.',
      );
    }

    if (!isTestnet && !isMainnet) {
      throw Exception(
        'Invalid Stellar network configuration: $network',
      );
    }
  }

  /// The account as Horizon returns it.
  Future<Map<String, dynamic>> getAccount({
    required String publicKey,
  }) async {
    if (!RegExp(r'^G[A-Z2-7]{55}$').hasMatch(publicKey)) {
      throw Exception('Unable to retrieve Stellar account: invalid address');
    }
    final base = horizonUrl.replaceAll(RegExp(r'/+$'), '');
    final http.Response response;
    try {
      response = await client
          .get(Uri.parse('$base/accounts/$publicKey'))
          .timeout(const Duration(seconds: 20));
    } catch (e) {
      throw Exception('Unable to retrieve Stellar account: $e');
    }
    if (response.statusCode != 200) {
      throw Exception(
        'Unable to retrieve Stellar account: Horizon returned ${response.statusCode}',
      );
    }
    final body = jsonDecode(response.body);
    if (body is! Map<String, dynamic>) {
      throw Exception('Unable to retrieve Stellar account: unexpected response');
    }
    return body;
  }

  Future<List<Map<String, dynamic>>> getBalances({
    required String publicKey,
  }) async {
    final account = await getAccount(publicKey: publicKey);
    final balances = account['balances'];
    if (balances is! List) return const [];

    return balances.whereType<Map>().map((balance) {
      return {
        'assetType': balance['asset_type'] as String?,
        'balance': balance['balance'] as String?,
        'assetCode': balance['asset_code'] as String?,
        'assetIssuer': balance['asset_issuer'] as String?,
      };
    }).toList();
  }
}
