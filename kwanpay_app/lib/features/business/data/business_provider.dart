import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'business_models.dart';
import 'business_service.dart';

final businessServiceProvider = Provider<BusinessService>((ref) => BusinessService());

/// The business this person registered, or null.
final myBusinessProvider = FutureProvider.autoDispose<OwnedBusiness?>(
  (ref) => ref.watch(businessServiceProvider).myBusiness(),
);

/// What someone said they use KwanPay for. It only decides which Home they
/// see first; it gives no rights.
enum AccountUse { travel, business }

final accountUseProvider = Provider.autoDispose<AccountUse?>(
  (ref) => AccountUse.values.asNameMap()[Supabase.instance.client.auth.currentUser?.userMetadata?['account_use']],
);

/// Kept with the account, so it follows them to a new phone.
Future<void> saveAccountUse(AccountUse use) =>
    Supabase.instance.client.auth.updateUser(UserAttributes(data: {'account_use': use.name}));
