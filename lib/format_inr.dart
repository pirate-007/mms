int? parseInr(String input) {
  final match = RegExp(r'^(-?)(\d+)(?:\.(\d{1,2}))?$').firstMatch(input.trim());
  if (match == null) return null;
  return int.tryParse(
    '${match[1]}${match[2]}${(match[3] ?? '').padRight(2, '0')}',
  );
}

String formatInr(int amountMinor) {
  final digits = amountMinor.toString().replaceFirst('-', '').padLeft(3, '0');
  final rupees = digits.substring(0, digits.length - 2);
  final grouped = rupees.replaceAllMapped(
    RegExp(r'\B(?=(?:\d{2})*\d{3}$)'),
    (_) => ',',
  );
  final paise = digits.substring(digits.length - 2);
  return '${amountMinor < 0 ? '−' : ''}₹$grouped.$paise';
}
