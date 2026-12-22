/// Detects a Nigerian phone number's network from its prefix, so Airtime/
/// Data purchase screens can auto-select MTN/Airtel/Glo/9mobile instead of
/// making the user pick it manually every time. Prefix lists are the
/// standard, widely-published NCC-assigned ranges for each network --
/// covers the common day-to-day prefixes, not every obscure block ever
/// issued, so this is a helpful default rather than a guaranteed match:
/// callers should let the user override the detected network if it's
/// wrong, never lock the selector to it.
const Map<String, List<String>> _networkPrefixes = {
  'mtn': ['0803', '0806', '0703', '0706', '0813', '0814', '0816', '0810', '0903', '0906', '0913', '0916', '0704'],
  'airtel': ['0802', '0808', '0812', '0708', '0701', '0902', '0907', '0901', '0904', '0912'],
  'glo': ['0805', '0807', '0705', '0815', '0811', '0905', '0915'],
  '9mobile': ['0809', '0817', '0818', '0908', '0909'],
};

/// Returns one of 'mtn' | 'airtel' | 'glo' | '9mobile', or null if the
/// number is too short or doesn't match a known prefix. Accepts local
/// (0803...) or international (+234803.../234803...) formats.
String? detectNetwork(String rawPhone) {
  var digits = rawPhone.replaceAll(RegExp(r'\D'), '');
  if (digits.startsWith('234')) digits = '0${digits.substring(3)}';
  if (digits.length < 4) return null;
  final prefix = digits.substring(0, 4);
  for (final entry in _networkPrefixes.entries) {
    if (entry.value.contains(prefix)) return entry.key;
  }
  return null;
}
