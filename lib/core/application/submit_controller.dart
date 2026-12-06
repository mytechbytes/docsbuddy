import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../error/app_failure.dart';

/// Base for form controllers: `state` is the in-flight status, failures are normalised to [AppFailure],
/// stored in `state` and rethrown. Subclasses must resolve dependencies before the first `await`:
/// auto-disposed controllers may have lost `ref` by the time a save ends.
abstract class SubmitController extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {}

  Future<T> submit<T>(Future<T> Function() action) async {
    state = const AsyncLoading();
    try {
      final result = await action();
      if (ref.mounted) state = const AsyncData(null);
      return result;
    } catch (e, st) {
      final failure = AppFailure.from(e);
      if (ref.mounted) state = AsyncError(failure, st);
      throw failure;
    }
  }
}

/// What a save that also uploads files gives back: the saved thing, and how many of the [uploads] attempted failed.
/// A failed file does not fail the save (the asset or service exists); the screen says how many were lost, so the
/// person can add them again.
class Saved<T> {
  const Saved(this.value, {this.failedUploads = 0, this.uploads = 0});

  final T value;
  final int failedUploads;
  final int uploads;
}
