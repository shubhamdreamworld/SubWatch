/// Ready-made Indian services, so adding one is two taps.
///
/// Prices are the published plans as found in October 2026; services change
/// them often, so the add screen always lets the person correct the price,
/// and [kPresetPricesAsOf] is shown beside them.
library;

import '../models/subscription.dart';

const String kPresetPricesAsOf = 'Oct 2026';

class PresetPlan {
  const PresetPlan(this.name, this.price, this.cycle);
  final String name;
  final double price;
  final BillingCycle cycle;
}

class Preset {
  const Preset({
    required this.id,
    required this.name,
    required this.color,
    required this.plans,
    this.searchUrl,
    this.category = 'Streaming',
  });

  final String id;
  final String name;

  /// ARGB, the service's own colour, for the list's badge.
  final int color;
  final List<PresetPlan> plans;

  /// A search page on the service's website; `{q}` is the title. Opening it
  /// hands over to the service's app where one is installed.
  final String? searchUrl;
  final String category;
}

const List<Preset> kPresets = [
  Preset(
    id: 'netflix',
    name: 'Netflix',
    color: 0xFFE50914,
    searchUrl: 'https://www.netflix.com/search?q={q}',
    plans: [
      PresetPlan('Mobile', 149, BillingCycle.monthly),
      PresetPlan('Basic', 199, BillingCycle.monthly),
      PresetPlan('Standard', 499, BillingCycle.monthly),
      PresetPlan('Premium', 649, BillingCycle.monthly),
    ],
  ),
  Preset(
    id: 'prime',
    name: 'Prime Video',
    color: 0xFF00A8E1,
    searchUrl: 'https://www.primevideo.com/search/?phrase={q}',
    plans: [
      PresetPlan('Monthly', 299, BillingCycle.monthly),
      PresetPlan('Yearly', 1499, BillingCycle.yearly),
    ],
  ),
  Preset(
    id: 'jiohotstar',
    name: 'JioHotstar',
    color: 0xFF1F2A8A,
    searchUrl: 'https://www.hotstar.com/in/explore?search_query={q}',
    plans: [
      PresetPlan('Mobile', 79, BillingCycle.monthly),
      PresetPlan('Mobile (yearly)', 499, BillingCycle.yearly),
      PresetPlan('Super', 149, BillingCycle.monthly),
      PresetPlan('Super (yearly)', 1099, BillingCycle.yearly),
      PresetPlan('Premium', 299, BillingCycle.monthly),
    ],
  ),
  Preset(
    id: 'youtube_premium',
    name: 'YouTube Premium',
    color: 0xFFFF0000,
    searchUrl: 'https://www.youtube.com/results?search_query={q}',
    plans: [
      PresetPlan('Individual', 189, BillingCycle.monthly),
      PresetPlan('Individual (yearly)', 1490, BillingCycle.yearly),
    ],
  ),
  Preset(
    id: 'airtel_xstream',
    name: 'Airtel Xstream Play',
    color: 0xFFE40000,
    plans: [
      PresetPlan('Monthly', 149, BillingCycle.monthly),
    ],
  ),
  Preset(
    id: 'google_one',
    name: 'Google One',
    color: 0xFF1A73E8,
    category: 'Cloud storage',
    plans: [
      PresetPlan('100 GB', 130, BillingCycle.monthly),
      PresetPlan('100 GB (yearly)', 1300, BillingCycle.yearly),
    ],
  ),
  Preset(
    id: 'chatgpt',
    name: 'ChatGPT Plus',
    color: 0xFF10A37F,
    category: 'Apps',
    plans: [
      PresetPlan('Plus', 1999, BillingCycle.monthly),
    ],
  ),
];

Preset? presetById(String? id) {
  for (final p in kPresets) {
    if (p.id == id) return p;
  }
  return null;
}
