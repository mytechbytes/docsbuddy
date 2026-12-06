/// The currency prices are shown in (device-local, a way of writing the number: nothing is converted, and the server
/// keeps the number only).
enum Currency {
  inr('INR', '₹'),
  usd('USD', r'$'),
  eur('EUR', '€'),
  gbp('GBP', '£'),
  aed('AED', 'AED'),
  aud('AUD', r'A$'),
  cad('CAD', r'C$'),
  sgd('SGD', r'S$');

  const Currency(this.code, this.symbol);
  final String code;
  final String symbol;

  static Currency fromName(String? name) => Currency.values.asNameMap()[name] ?? Currency.inr;
}

/// Persistence for [Currency] (device-local, not synced).
abstract interface class CurrencyStore {
  Currency load();
  Future<void> save(Currency currency);
}

/// Kept in memory: what a test or a build without storage uses.
class InMemoryCurrencyStore implements CurrencyStore {
  Currency _value = Currency.inr;

  @override
  Currency load() => _value;

  @override
  Future<void> save(Currency currency) async => _value = currency;
}
