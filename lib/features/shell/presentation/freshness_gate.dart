import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/core_providers.dart';
import '../../auth/application/auth_providers.dart';
import '../../catalog/application/catalog_providers.dart';

/// Keeps what the screens show current as time passes: the "days left" of every reminder are worked out from the date, so
/// the lists are read again when the app comes back to the front and when the date changes while it is open. (Without
/// this, a phone that was left open overnight still said "3 days left" the next morning.)
class FreshnessGate extends ConsumerStatefulWidget {
  const FreshnessGate({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<FreshnessGate> createState() => _FreshnessGateState();
}

class _FreshnessGateState extends ConsumerState<FreshnessGate> with WidgetsBindingObserver {
  Timer? _midnight;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scheduleMidnight();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _midnight?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refresh();
      // The timer may have been held while the app slept.
      _scheduleMidnight();
    }
  }

  void _refresh() {
    if (ref.read(authStateProvider).value != true) return;
    ref.read(catalogRefresherProvider).all();
  }

  void _scheduleMidnight() {
    _midnight?.cancel();
    final now = ref.read(clockProvider)();
    final next = DateTime(now.year, now.month, now.day + 1, 0, 0, 5);
    _midnight = Timer(next.difference(now), () {
      if (!mounted) return;
      _refresh();
      _scheduleMidnight();
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
