import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/models/person.dart';
import '../../core/services/people_service.dart';
import '../../core/utils/destination.dart';
import '../../core/utils/money_error.dart';

/// Works out what was typed, and finds who a tag belongs to a moment after
/// typing stops. Answers for text that has since changed are ignored.
class PersonLookup extends ChangeNotifier {
  final PeopleService _people;
  PersonLookup(this._people);

  Timer? _wait;
  int _turn = 0;
  bool _gone = false;

  Destination? destination;
  Person? person;
  bool searching = false;
  String? problem;

  void type(String text) {
    _wait?.cancel();
    _turn++;
    destination = Destination.parse(text);
    person = null;
    problem = null;
    final to = destination;
    searching = to is TagDestination;
    notifyListeners();
    if (to is TagDestination) {
      final turn = _turn;
      _wait = Timer(const Duration(milliseconds: 450), () => _find(to.tag, turn));
    }
  }

  Future<void> _find(String tag, int turn) async {
    Person? found;
    String? wrong;
    try {
      found = await _people.find(tag);
      wrong = found == null
          ? 'Nobody else has that tag. Check the spelling.'
          : found.canReceive
          ? null
          : "${found.name} hasn't set up their wallet yet.";
    } catch (error) {
      wrong = moneyErrorMessage(error);
    }
    if (_gone || turn != _turn) return;
    person = found;
    problem = wrong;
    searching = false;
    notifyListeners();
  }

  /// One line under the field.
  String? get help {
    if (person != null && problem == null) return person!.name;
    if (searching) return 'Looking…';
    return switch (destination) {
      TripDestination() => 'That is a trip link. Open it with Scan to pay, or tap it.',
      PhoneDestination() => 'Mobile Money is coming soon. Use a KwanPay tag for now.',
      WalletDestination() => 'Sending to a USDC wallet is coming soon. Use a KwanPay tag for now.',
      _ => null,
    };
  }

  @override
  void dispose() {
    _gone = true;
    _wait?.cancel();
    super.dispose();
  }
}
