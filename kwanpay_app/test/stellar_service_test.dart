import 'dart:convert';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kwanpay_app/core/services/stellar/stellar_service.dart';

const _address = 'GBBD47IF6LWK7P7MDEVSCWR7DPUWV3NY3DTQEVFL4NAT4AQH3ZLLFLA5';

void main() {
  setUpAll(() {
    dotenv.loadFromString(envString: 'STELLAR_NETWORK=testnet\nSTELLAR_HORIZON_URL=https://horizon.test/');
  });

  test('reads balances from Horizon', () async {
    Uri? asked;
    StellarService().client = MockClient((request) async {
      asked = request.url;
      return http.Response(
        jsonEncode({
          'balances': [
            {'asset_type': 'native', 'balance': '1.5000000'},
            {
              'asset_type': 'credit_alphanum4',
              'asset_code': 'USDC',
              'asset_issuer': _address,
              'balance': '12.3400000',
            },
          ],
        }),
        200,
      );
    });

    final balances = await StellarService().getBalances(publicKey: _address);

    expect(asked.toString(), 'https://horizon.test/accounts/$_address');
    expect(balances, hasLength(2));
    expect(balances[0], {'assetType': 'native', 'balance': '1.5000000', 'assetCode': null, 'assetIssuer': null});
    expect(balances[1]['assetCode'], 'USDC');
    expect(balances[1]['balance'], '12.3400000');
  });

  test('a missing account is an error, not an empty wallet', () async {
    StellarService().client = MockClient((_) async => http.Response('{"status":404}', 404));
    expect(StellarService().getBalances(publicKey: _address), throwsException);
  });

  test('refuses anything that is not a Stellar address', () async {
    StellarService().client = MockClient((_) async => fail('should not call Horizon'));
    expect(StellarService().getBalances(publicKey: '../admin'), throwsException);
  });
}
