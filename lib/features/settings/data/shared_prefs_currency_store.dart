import 'package:shared_preferences/shared_preferences.dart';

import '../domain/currency.dart';

class SharedPrefsCurrencyStore implements CurrencyStore {
  SharedPrefsCurrencyStore(this._prefs);

  final SharedPreferences _prefs;
  static const _key = 'currency';

  @override
  Currency load() => Currency.fromName(_prefs.getString(_key));

  @override
  Future<void> save(Currency currency) => _prefs.setString(_key, currency.name);
}
