import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'business_models.dart';
import 'business_service.dart';

final businessServiceProvider = Provider<BusinessService>((ref) => BusinessService());

/// The business this person registered, or null. The first look after it is
/// approved also gets it ready to take payments, so Ask for payment simply
/// appears on Home.
final myBusinessProvider = FutureProvider.autoDispose<OwnedBusiness?>((ref) async {
  final service = ref.watch(businessServiceProvider);
  final business = await service.myBusiness();
  if (business == null || !business.isApproved || business.canTakePayments) return business;
  try {
    await service.openReceivingAccount();
    return await service.myBusiness();
  } catch (_) {
    // Their business page says what went wrong and can try again.
    return business;
  }
});
