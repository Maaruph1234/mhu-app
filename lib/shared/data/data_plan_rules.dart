// Mirrors src/lib/dataPlanMarkups.ts and isVoicePlan() in
// src/lib/dataPlanCategories.ts in the web project -- keep all three in sync.
//
// VTpass's /pay ignores `amount` when a variation_code is sent, so a markup
// is pure margin: the customer is charged the marked-up price here, VTpass
// bills us its own price for the same plan.

/// Naira added on top of VTpass's price, keyed by VTpass variation_code.
const Map<String, double> dataPlanMarkups = {
  // MTN
  'mtn-1tb-110000': 20000,
  'mtn-400gb-50000': 10000,
  'mtn-600gb-75000': 5000,
  // Glo
  'glo5000': 500,
  'glo10000': 500,
  'glo-monthly-10000': 500,
  'glo15000': 3000,
  'glo20000': 3000,
  'glo-mega-60000': 7000,
  'glo-mega-100000': 20000, // UNVERIFIED code -- confirm on the live list
  // Airtel
  'airt-1500': 100,
  'airt-1500-2': 100,
  'airt-10000': 1000,
  'airt-15000': 1500,
  // 9mobile
  'eti-110000': 5000,
};

double applyDataPlanMarkup(String code, double price) =>
    price + (dataPlanMarkups[code] ?? 0);

/// Voice-call bundles (MTN Xtratalk, Airtel "Voice Bundle") ride on the data
/// service IDs but belong in their own "Voice Minutes" section.
bool isVoicePlan(String name) =>
    RegExp(r'\bxtratalk\b|\bvoice\s*bundle\b', caseSensitive: false).hasMatch(name);
