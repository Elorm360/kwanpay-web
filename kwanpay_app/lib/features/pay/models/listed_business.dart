import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// A business that has been through KwanPay's onboarding (registered,
/// reviewed and approved, with a receiving wallet). Only public fields.
class ListedBusiness {
  final String id;
  final String name;
  final String category;
  final String city;
  final String country;

  const ListedBusiness({
    required this.id,
    required this.name,
    required this.category,
    required this.city,
    required this.country,
  });

  factory ListedBusiness.fromJson(Map<String, dynamic> json) => ListedBusiness(
        id: json['id']?.toString() ?? '',
        name: (json['display_name'] as String?)?.trim() ?? '',
        category: (json['category'] as String?) ?? 'other',
        city: (json['city'] as String?)?.trim() ?? '',
        country: (json['country'] as String?)?.trim() ?? '',
      );

  /// Same categories as the business sign-up form on the website.
  static const categoryLabels = {
    'tours': 'Tours',
    'accommodation': 'Stays',
    'transport': 'Transport',
    'experiences': 'Experiences',
    'food': 'Food and drink',
    'other': 'Other',
  };

  static const _categoryIcons = {
    'tours': Icons.map_outlined,
    'accommodation': Icons.bed_outlined,
    'transport': Icons.directions_bus_outlined,
    'experiences': Icons.local_activity_outlined,
    'food': Icons.restaurant_outlined,
  };

  String get categoryLabel => categoryLabels[category] ?? 'Other';
  IconData get icon => _categoryIcons[category] ?? Icons.storefront_outlined;

  String get place {
    final parts = [city, _countryName(country)].where((p) => p.isNotEmpty);
    return parts.join(', ');
  }

  static String _countryName(String code) => const {
        'GH': 'Ghana',
        'NG': 'Nigeria',
        'KE': 'Kenya',
        'ZA': 'South Africa',
        'RW': 'Rwanda',
      }[code] ??
      code;

  /// Matches a search over name, category and place.
  bool matches(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return name.toLowerCase().contains(q) ||
        categoryLabel.toLowerCase().contains(q) ||
        place.toLowerCase().contains(q);
  }
}

class ListedBusinessService {
  final _supabase = Supabase.instance.client;

  Future<List<ListedBusiness>> list() async {
    final data = await _supabase.rpc('list_kwanpay_businesses');
    if (data is! List) return const [];
    return data
        .whereType<Map>()
        .map((row) => ListedBusiness.fromJson(Map<String, dynamic>.from(row)))
        .where((b) => b.id.isNotEmpty && b.name.isNotEmpty)
        .toList();
  }
}
