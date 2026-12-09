import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_navigation_flutter/google_navigation_flutter.dart';

import 'pilot_policy.dart';

const _configChannel = MethodChannel('maisgas.navpilot/config');

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    try {
      final notices = await _configChannel.invokeListMethod<String>(
        'readGoogleNotices',
      );
      for (final notice in notices ?? const <String>[]) {
        yield LicenseEntryWithLineBreaks(const [
          'Google Maps Navigation SDK',
        ], notice);
      }
    } on MissingPluginException {
      // Android only.
    } on PlatformException {
      // Missing bundled notices never enable navigation.
    }
  });
  runApp(PilotApp());
}

Future<bool> hasConfiguredKey() async {
  try {
    return await _configChannel.invokeMethod<bool>('isConfigured') ?? false;
  } on PlatformException {
    return false;
  } on MissingPluginException {
    return false;
  }
}

class PilotApp extends StatelessWidget {
  PilotApp({super.key, Future<bool>? configured, PilotRequestGate? gate})
    : configured = configured ?? hasConfiguredKey(),
      gate = gate ?? PilotRequestGate();

  final Future<bool> configured;
  final PilotRequestGate gate;

  @override
  Widget build(BuildContext context) => MaterialApp(
    theme: ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xffff6a13)),
    ),
    home: _PilotHome(configured: configured, gate: gate),
  );
}

class _PilotHome extends StatelessWidget {
  const _PilotHome({required this.configured, required this.gate});
  final Future<bool> configured;
  final PilotRequestGate gate;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('+Gás · Piloto')),
    body: FutureBuilder<bool>(
      future: configured,
      builder: (context, snapshot) => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(Icons.navigation_outlined, size: 48),
                const SizedBox(height: 18),
                Text(
                  'Navegação em Moçâmedes',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 12),
                const Text(
                  'Só para teste, em modo carro, com um destino fixo no centro de Moçâmedes. '
                  'Esta app não usa contas, moradas de clientes nem encomendas do +Gás.',
                ),
                const SizedBox(height: 12),
                const Text(
                  'Ao iniciar, a tua posição GPS será partilhada com o Google para calcular a rota. '
                  'Começa com o carro parado.',
                ),
                const SizedBox(height: 10),
                const Text(
                  'Segue a sinalização e as condições reais da estrada. '
                  'Qualquer portagem ou outro custo da rota é da responsabilidade do condutor.',
                ),
                const SizedBox(height: 24),
                if (snapshot.connectionState != ConnectionState.done)
                  const LinearProgressIndicator()
                else if (snapshot.data != true)
                  const Text(
                    'Piloto bloqueado: falta configurar a chave do Google Maps.',
                  )
                else
                  FilledButton.icon(
                    icon: const Icon(Icons.directions_car_outlined),
                    label: const Text('Abrir teste do Google'),
                    onPressed: () => Navigator.of(context).push<void>(
                      MaterialPageRoute<void>(
                        builder: (_) => _NavigationTest(gate: gate),
                      ),
                    ),
                  ),
                const SizedBox(height: 16),
                TextButton(
                  onPressed: () => showLicensePage(
                    context: context,
                    applicationName: '+Gás · Piloto',
                  ),
                  child: const Text('Licenças'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _NavigationTest extends StatefulWidget {
  const _NavigationTest({required this.gate});
  final PilotRequestGate gate;

  @override
  State<_NavigationTest> createState() => _NavigationTestState();
}

class _NavigationTestState extends State<_NavigationTest> {
  bool _opening = true, _session = false, _busy = false, _guiding = false;
  bool _inside = false, _arrived = false, _hasPosition = false;
  String _status = 'A verificar GPS e permissões…';
  String? _eta, _distance;
  GoogleNavigationViewController? _view;
  StreamSubscription<RoadSnappedLocationUpdatedEvent>? _position;
  StreamSubscription<RemainingTimeOrDistanceChangedEvent>? _remaining;
  StreamSubscription<OnArrivalEvent>? _arrival;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_openSession());
    });
  }

  void _message(String value) {
    if (mounted) setState(() => _status = value);
  }

  Future<void> _openSession() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        _message('Activa a localização e volta a abrir o teste.');
        return;
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied && mounted) {
        permission = await Geolocator.requestPermission();
      }
      if (!mounted) return;
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        _message('Permite o acesso à localização nas definições do Android.');
        return;
      }
      if (!await GoogleMapsNavigator.areTermsAccepted()) {
        if (!mounted) return;
        final accepted = await GoogleMapsNavigator.showTermsAndConditionsDialog(
          'Navegação Google',
          '+Gás',
        );
        if (!accepted) {
          _message(
            'Sem aceitar os termos do Google, não se inicia a navegação.',
          );
          return;
        }
      }
      if (!mounted) return;
      await GoogleMapsNavigator.initializeNavigationSession(
        abnormalTerminationReportingEnabled: false,
        taskRemovedBehavior: TaskRemovedBehavior.quitService,
      );
      if (!mounted) {
        await _cleanup();
        return;
      }
      _session = true;
      final position =
          await GoogleMapsNavigator.setRoadSnappedLocationUpdatedListener((
            event,
          ) {
            if (!mounted) return;
            final p = event.location;
            final inside = isPilotOrigin(p.latitude, p.longitude);
            if (_hasPosition && _inside == inside) return;
            setState(() {
              _inside = inside;
              _hasPosition = true;
              if (!_guiding && !_busy && !widget.gate.used) {
                _status = inside
                    ? 'GPS pronto. Podes calcular uma rota de teste.'
                    : 'O teste está limitado a Moçâmedes.';
              }
            });
          });
      if (!mounted) {
        await position.cancel();
        return;
      }
      _position = position;
      _arrival = GoogleMapsNavigator.setOnArrivalListener((_) {
        if (mounted && _guiding) unawaited(_finish(arrived: true));
      });
      if (_status == 'A verificar GPS e permissões…') {
        _message('A aguardar uma posição GPS…');
      }
    } catch (_) {
      if (_session) {
        await _cleanup();
        _session = false;
      }
      _message(
        'Não foi possível iniciar o Google. Verifica a chave, o Google Play Services e a ligação.',
      );
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  Future<void> _setView(GoogleNavigationViewController view) async {
    try {
      await view.setMyLocationEnabled(true);
      if (mounted) setState(() => _view = view);
    } catch (_) {
      _message('Não foi possível carregar o mapa do Google.');
    }
  }

  Future<void> _route() async {
    final view = _view;
    if (_busy ||
        !_session ||
        !_inside ||
        view == null ||
        !widget.gate.reserve())
      return;
    setState(() {
      _busy = true;
      _status = 'A pedir uma rota ao Google…';
    });
    try {
      final status = await GoogleMapsNavigator.setDestinations(
        Destinations(
          waypoints: [
            NavigationWaypoint.withLatLngTarget(
              title: 'Moçâmedes · destino de teste',
              target: const LatLng(latitude: -15.1961, longitude: 12.1522),
            ),
          ],
          displayOptions: NavigationDisplayOptions(
            showDestinationMarkers: true,
          ),
          routingOptions: RoutingOptions(
            travelMode: NavigationTravelMode.driving,
          ),
        ),
      );
      if (!mounted) return;
      if (status != NavigationRouteStatus.statusOk) {
        _message(switch (status) {
          NavigationRouteStatus.quotaExceeded ||
          NavigationRouteStatus.quotaCheckFailed =>
            'O limite do piloto foi atingido. Não vamos repetir o pedido.',
          NavigationRouteStatus.apiKeyNotAuthorized =>
            'A chave não está autorizada no Google Cloud.',
          NavigationRouteStatus.locationUnknown ||
          NavigationRouteStatus.locationUnavailable =>
            'O Google ainda não conseguiu obter a tua localização.',
          NavigationRouteStatus.routeNotFound =>
            'O Google não encontrou uma rota até ao destino de teste.',
          _ =>
            'Não foi possível calcular a rota. Não vamos repetir automaticamente.',
        });
        return;
      }
      await view.setNavigationUIEnabled(true);
      if (!mounted) return;
      await GoogleMapsNavigator.startGuidance();
      if (!mounted) return;
      setState(() {
        _guiding = true;
        _status = 'Rota de teste activa · Modo carro';
      });
      _remaining =
          GoogleMapsNavigator.setOnRemainingTimeOrDistanceChangedListener(
            (event) => _estimate(event.remainingTime, event.remainingDistance),
            remainingTimeThresholdSeconds: 10,
            remainingDistanceThresholdMeters: 50,
          );
      try {
        final left = await GoogleMapsNavigator.getCurrentTimeAndDistance();
        _estimate(left.time, left.distance);
      } catch (_) {
        // Never manufacture an ETA if the service hasn't supplied it yet.
      }
    } catch (_) {
      await _stopRoute();
      if (mounted)
        setState(() {
          _guiding = false;
          _eta = _distance = null;
        });
      _message(
        'A navegação não iniciou. Reabre o teste depois de verificar a configuração.',
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _estimate(double seconds, double metres) {
    if (mounted && _guiding)
      setState(() {
        _eta = remainingTimeLabel(seconds);
        _distance = remainingDistanceLabel(metres);
      });
  }

  Future<void> _finish({bool arrived = false}) async {
    if (!_guiding) return;
    setState(() {
      _guiding = false;
      _arrived = arrived;
      _eta = _distance = null;
      _status = arrived
          ? 'Chegaste ao destino de teste.'
          : 'Navegação terminada.';
    });
    await _remaining?.cancel();
    _remaining = null;
    await _stopRoute();
  }

  Future<void> _stopRoute() async {
    try {
      await GoogleMapsNavigator.stopGuidance();
    } catch (_) {}
    try {
      await GoogleMapsNavigator.clearDestinations();
    } catch (_) {}
    try {
      await _view?.setNavigationUIEnabled(false);
    } catch (_) {}
  }

  Future<void> _cleanup() async {
    try {
      await _position?.cancel();
    } catch (_) {}
    try {
      await _arrival?.cancel();
    } catch (_) {}
    try {
      await _remaining?.cancel();
    } catch (_) {}
    await _stopRoute();
    try {
      await GoogleMapsNavigator.cleanup();
    } catch (_) {}
  }

  @override
  void dispose() {
    if (_session) unawaited(_cleanup());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Navegação Google · Piloto')),
    body: SafeArea(
      child: Column(
        children: [
          if (_session && !_opening)
            Expanded(
              child: GoogleMapsNavigationView(
                onViewCreated: (view) => unawaited(_setView(view)),
                initialNavigationUIEnabledPreference:
                    NavigationUIEnabledPreference.disabled,
              ),
            )
          else
            const Spacer(),
          if (_opening || _busy) const LinearProgressIndicator(),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(liveRegion: true, child: Text(_status)),
                if (_guiding && (_eta != null || _distance != null))
                  Text(
                    'Estimativa do Google Maps: ${[_eta, _distance].nonNulls.join(' · ')}',
                  ),
                const SizedBox(height: 8),
                if (_guiding)
                  OutlinedButton(
                    onPressed: _finish,
                    child: const Text('Terminar navegação'),
                  )
                else if (_session && !_arrived)
                  FilledButton(
                    onPressed:
                        _view != null && _inside && !_busy && !widget.gate.used
                        ? _route
                        : null,
                    child: Text(
                      widget.gate.used
                          ? 'Limite deste teste atingido'
                          : 'Calcular rota de teste',
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
