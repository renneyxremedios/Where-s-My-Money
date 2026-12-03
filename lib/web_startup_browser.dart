import 'dart:js_interop';

@JS('finishMoneyStartup')
external JSFunction? get _finishMoneyStartup;

void finishWebStartup() => _finishMoneyStartup?.callAsFunction();
