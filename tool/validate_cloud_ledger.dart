import 'dart:js_interop';

import 'package:wheres_my_money/ledger.dart';

@JS('wmmValidateCloudLedger')
external set _validator(JSFunction function);

void main() => _validator = _validSnapshot.toJS;

JSBoolean _validSnapshot(JSString raw) {
  try {
    Ledger.decode(raw.toDart, cloudLimits: true);
    return true.toJS;
  } catch (_) {
    return false.toJS;
  }
}
