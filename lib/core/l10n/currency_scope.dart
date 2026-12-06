import 'package:flutter/widgets.dart';

import '../../features/settings/domain/currency.dart';

/// The currency prices are written in, for every screen below it: a screen that shows a price rebuilds when it changes.
class CurrencyScope extends InheritedWidget {
  const CurrencyScope({super.key, required this.currency, required super.child});

  final Currency currency;

  /// Rupees where there is no scope (the app's default before anything is chosen).
  static Currency of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<CurrencyScope>()?.currency ?? Currency.inr;

  @override
  bool updateShouldNotify(CurrencyScope old) => old.currency != currency;
}
