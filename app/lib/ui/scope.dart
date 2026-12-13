import 'package:flutter/widgets.dart';

import '../data/app_state.dart';

class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child})
    : super(notifier: state);

  static AppState of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;

  /// Without rebuilding the caller when the state changes: for initState and callbacks.
  static AppState read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}

extension AppScopeContext on BuildContext {
  /// In build: the widget is built again when the state changes.
  AppState get app => AppScope.of(this);

  AppState get readApp => AppScope.read(this);
}
