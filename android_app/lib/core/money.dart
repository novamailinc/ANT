/// Money formatting for ANT. Bitcoin amounts are always shown in BTC.
/// Satoshis are the internal unit from the node. Fiat values come from the
/// live price service and are never invented when the price is missing.
library;

const int satsPerBtc = 100000000;

/// Formats satoshis as a BTC string with at least four decimal places.
/// Trailing zeros beyond four places are trimmed, so 100000 sats reads
/// 0.0010 and 1 sat reads 0.00000001.
String formatBtc(int sats, {bool withUnit = false}) {
  final negative = sats < 0;
  final absSats = sats.abs();
  final whole = absSats ~/ satsPerBtc;
  var fraction = (absSats % satsPerBtc).toString().padLeft(8, '0');
  while (fraction.length > 4 && fraction.endsWith('0')) {
    fraction = fraction.substring(0, fraction.length - 1);
  }
  final sign = negative ? '-' : '';
  final unit = withUnit ? ' BTC' : '';
  return '$sign$whole.$fraction$unit';
}

/// Signed BTC string for activity rows, for example +0.0010 or -0.0005.
String formatSignedBtc(int sats, {bool withUnit = false}) {
  if (sats > 0) return '+${formatBtc(sats, withUnit: withUnit)}';
  return formatBtc(sats, withUnit: withUnit);
}

/// Parses a user typed BTC amount into satoshis. Returns null when the
/// text is not a valid positive amount with at most eight decimals.
int? parseBtcToSats(String input) {
  final text = input.trim().replaceAll(',', '');
  if (text.isEmpty) return null;
  final match = RegExp(r'^(\d+)(?:\.(\d{1,8}))?$').firstMatch(text);
  if (match == null) return null;
  final whole = int.tryParse(match.group(1)!);
  if (whole == null || whole > 21000000) return null;
  final fractionText = (match.group(2) ?? '').padRight(8, '0');
  final fraction = int.tryParse(fractionText) ?? 0;
  final sats = whole * satsPerBtc + fraction;
  if (sats <= 0) return null;
  return sats;
}

/// Groups thousands with commas. 7842100 becomes 7,842,100.
String groupThousands(String digits) {
  final negative = digits.startsWith('-');
  final body = negative ? digits.substring(1) : digits;
  final buffer = StringBuffer();
  for (var i = 0; i < body.length; i++) {
    final fromEnd = body.length - i;
    buffer.write(body[i]);
    if (fromEnd > 1 && fromEnd % 3 == 1) buffer.write(',');
  }
  return negative ? '-$buffer' : buffer.toString();
}

/// Fiat value of a satoshi amount at a BTC price, formatted with the
/// currency symbol. USD keeps cents. NGN rounds to whole naira.
String formatFiat(int sats, double btcPrice, String currency) {
  final value = sats / satsPerBtc * btcPrice;
  if (currency == 'NGN') {
    return '₦${groupThousands(value.round().toString())}';
  }
  final fixed = value.toStringAsFixed(2);
  final parts = fixed.split('.');
  return '\$${groupThousands(parts[0])}.${parts[1]}';
}

/// Whole unit price line, for example $99,512 or ₦149,650,000.
String formatPrice(double btcPrice, String currency) {
  final symbol = currency == 'NGN' ? '₦' : '\$';
  return '$symbol${groupThousands(btcPrice.round().toString())}';
}

/// Shortens a long address or node identity for display.
/// bc1qxy2kgdygjrsqtz...8f3ka style, keeping the head and tail visible.
String shortenMiddle(String value, {int head = 18, int tail = 5}) {
  if (value.length <= head + tail + 3) return value;
  return '${value.substring(0, head)}...${value.substring(value.length - tail)}';
}
