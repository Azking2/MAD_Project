const maxLineCents = 99999999999;

final _transactionNumber = RegExp(
  r'^(?:(?:[0-9]+|[0-9]{1,3}(?:,[0-9]{3})+)(?:[.]([0-9]+))?|[.]([0-9]+))$',
);

double? parseTransactionNumber(String text, int precision) {
  final value = text.trim();
  final match = _transactionNumber.firstMatch(value);
  final fraction = match?.group(1) ?? match?.group(2) ?? "";
  if (match == null || fraction.length > precision) return null;
  final number = double.tryParse(value.replaceAll(",", ""));
  return number != null && number > 0 && number <= 999999999 ? number : null;
}

int lineCents(double quantity, double unitPrice) {
  final milliunits = BigInt.from((quantity * 1000).round());
  final unitCents = BigInt.from((unitPrice * 100).round());
  // Round each line to whole cents, with positive midpoint ties rounding up.
  final cents =
      (milliunits * unitCents + BigInt.from(500)) ~/ BigInt.from(1000);
  return cents.toInt();
}
