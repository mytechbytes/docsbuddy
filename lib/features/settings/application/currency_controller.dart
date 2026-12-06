import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/currency.dart';

final currencyStoreProvider = Provider<CurrencyStore>((ref) => InMemoryCurrencyStore());

class CurrencyController extends Notifier<Currency> {
  @override
  Currency build() => ref.watch(currencyStoreProvider).load();

  Future<void> set(Currency currency) async {
    await ref.read(currencyStoreProvider).save(currency);
    state = currency;
  }
}

final currencyProvider = NotifierProvider<CurrencyController, Currency>(CurrencyController.new);
