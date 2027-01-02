int productUnitPrice(int base, Object? tiers, int quantity) {
  if (tiers is! List) return base;
  var minimum = 1;
  var price = base;
  for (final tier in tiers) {
    if (tier is! Map) continue;
    final min = tier['min_quantity'];
    final value = tier['value'];
    if (min is! int ||
        value is! num ||
        min < 2 ||
        min > quantity ||
        min <= minimum ||
        value < 0 ||
        !value.isFinite)
      continue;
    final candidate = tier['mode'] == 'percent'
        ? (base * (1 - value / 100)).round()
        : value.round();
    minimum = min;
    price = candidate.clamp(0, base).toInt();
  }
  return price;
}
