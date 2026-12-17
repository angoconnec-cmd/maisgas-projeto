import 'dart:js_interop';

@JS('maisGasPush.supported')
external JSBoolean? get _supported;

@JS('maisGasPush.permission')
external JSString _permission();

@JS('maisGasPush.token')
external JSPromise<JSString> _token(JSBoolean ask);

@JS('maisGasPush.stop')
external JSPromise<JSBoolean> _stop();

@JS('maisGasPush.setActive')
external void _setActive(JSBoolean active);

bool get supported {
  try {
    return _supported?.toDart ?? false;
  } catch (_) {
    return false;
  }
}

String get permission => _permission().toDart;
Future<String> token(bool ask) async => (await _token(ask.toJS).toDart).toDart;
Future<void> stop() async {
  await _stop().toDart;
}

void setActive(bool active) => _setActive(active.toJS);
