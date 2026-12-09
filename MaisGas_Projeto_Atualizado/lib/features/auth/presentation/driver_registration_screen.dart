import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/services/contact_profile_service.dart';
import '../../../shared/widgets/logout_button.dart';
import '../../home/presentation/vendor_main_screen.dart';
import '../../profile/presentation/account_profile_screen.dart';
import 'driver_verification_form.dart';

class DriverRegistrationScreen extends StatefulWidget {
  const DriverRegistrationScreen({super.key});
  @override
  State<DriverRegistrationScreen> createState() =>
      _DriverRegistrationScreenState();
}

class _DriverRegistrationScreenState extends State<DriverRegistrationScreen> {
  final _form = GlobalKey<FormState>();
  String _name = '';
  String _phone = '';
  bool _profileReady = false;
  DateTime? _birthDate;
  DateTime? _serverDate;
  bool _accepting = false;
  bool _submitted = false;
  final _plate = TextEditingController();
  final _documents = <String, Uint8List>{};
  final _uploadedPaths = <String, String>{};
  final _random = Random.secure();
  final _client = Supabase.instance.client;
  int _step = 0;
  String _vehicle = 'car';
  bool _trained = false;
  bool _busy = false;
  bool _loading = true;
  String? _error;
  Map<String, dynamic>? _driver;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final id = _client.auth.currentUser!.id;
      final profile = await ContactProfileService.instance.load();
      final profileReady = await ContactProfileService.instance.isComplete();
      final driver = await _client
          .from('drivers')
          .select('approval_status,rejection_reason')
          .eq('id', id)
          .maybeSingle();
      Map<String, dynamic>? registration;
      if (driver?['approval_status'] != 'approved') {
        try {
          final result = await _client.rpc('driver_document_enrolment');
          if (result is Map) registration = Map<String, dynamic>.from(result);
        } catch (_) {
          // Do not collect documents when the secure flow is unavailable.
        }
      }
      if (!mounted) return;
      _name = profile.name;
      _phone = profile.phone;
      setState(() {
        _driver = driver;
        _profileReady = profileReady;
        _serverDate = DateTime.tryParse(
          registration?['today']?.toString() ?? '',
        );
        _accepting = registration?['accepting'] == true && _serverDate != null;
        _submitted = registration?['submitted'] == true;
        _loading = false;
        _error = null;
      });
      if (driver?['approval_status'] == 'approved') {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const VendorMainScreen()),
        );
      }
    } catch (_) {
      if (mounted)
        setState(() {
          _loading = false;
          _error = 'Não foi possível consultar o cadastro. Tente novamente.';
        });
    }
  }

  Future<void> _selectBirthDate(FormFieldState<DateTime> state) async {
    final today = _serverDate;
    if (today == null) return;
    final chosen = await showDatePicker(
      context: context,
      helpText: 'Escolha a sua data de nascimento',
      firstDate: DateTime(1900),
      lastDate: today,
      initialDate:
          _birthDate ??
          DateTime(
            today.year - 18,
            today.month,
            today.day,
          ).subtract(const Duration(days: 1)),
      initialEntryMode: DatePickerEntryMode.calendarOnly,
    );
    if (!mounted || chosen == null || !state.mounted) return;
    setState(() => _birthDate = chosen);
    state.didChange(chosen);
  }

  Future<void> _selectDocument(String kind) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final file = await ImagePicker().pickImage(source: ImageSource.gallery);
      if (file == null) return;
      if (await file.length() > maxDriverDocumentSourceBytes) {
        throw const FormatException();
      }
      final bytes = await prepareDriverDocumentImage(await file.readAsBytes());
      if (mounted)
        setState(() {
          _documents[kind] = bytes;
          _uploadedPaths.remove(kind);
        });
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Escolha uma fotografia JPEG, PNG ou WebP até 15 MB.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  List<String> get _requiredDocuments => [
    'bi',
    if (driverRequiresLicence(_vehicle)) 'licence',
    'vehicle',
  ];

  Future<void> _uploadDocument(String kind, String userId) async {
    if (_uploadedPaths.containsKey(kind)) return;
    final document = _documents[kind]!;
    final random = List.generate(
      16,
      (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    final path = '$userId/$kind-$random.png';
    await _client.storage
        .from('driver-verification-private')
        .uploadBinary(
          path,
          document,
          fileOptions: FileOptions(contentType: 'image/png', cacheControl: '0'),
        );
    _uploadedPaths[kind] = path;
  }

  Future<void> _editProfile() async {
    final saved = await openProfileEditor(context);
    if (saved && mounted) await _load();
  }

  Future<void> _next() async {
    if (!_accepting) return;
    if (!_profileReady) {
      setState(
        () => _error =
            'Complete o nome, o telefone e a fotografia de perfil para continuar.',
      );
      return;
    }
    if (_step == 0 && !_form.currentState!.validate()) return;
    if (_step == 1 && !_requiredDocuments.every(_documents.containsKey)) {
      setState(
        () => _error =
            'Seleccione todos os documentos obrigatórios para continuar.',
      );
      return;
    }
    if (_step < 2) {
      setState(() {
        _step++;
        _error = null;
      });
      return;
    }
    if (!_trained) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final birthDate = _birthDate;
      final serverDate = _serverDate;
      if (birthDate == null ||
          serverDate == null ||
          !driverIsAdult(birthDate, serverDate)) {
        throw const FormatException();
      }
      final userId = _client.auth.currentUser!.id;
      for (final kind in _requiredDocuments) {
        if (!mounted || _client.auth.currentUser?.id != userId) return;
        await _uploadDocument(kind, userId);
      }
      if (!mounted || _client.auth.currentUser?.id != userId) return;
      await _client.rpc(
        'submit_driver_application_verified',
        params: {
          'p_vehicle': _vehicle,
          'p_plate': _plate.text.trim(),
          'p_birth_date': driverBirthDateParam(birthDate),
          'p_bi_path': _uploadedPaths['bi'],
          'p_licence_path': driverRequiresLicence(_vehicle)
              ? _uploadedPaths['licence']
              : null,
          'p_vehicle_path': _uploadedPaths['vehicle'],
          'p_training': _trained,
        },
      );
      _documents.clear();
      _uploadedPaths.clear();
      _birthDate = null;
      _step = 0;
      await _load();
    } catch (error) {
      if (mounted)
        setState(
          () => _error = isIncompleteContactProfile(error)
              ? 'Complete a fotografia e o telefone do perfil e tente novamente.'
              : 'Não foi possível enviar o cadastro. As fotografias continuam seleccionadas neste ecrã. Tente novamente.',
        );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _field(
    TextEditingController controller,
    String label,
    int minimum, {
    TextInputType? keyboard,
  }) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: TextFormField(
      controller: controller,
      keyboardType: keyboard,
      decoration: InputDecoration(labelText: label),
      validator: (value) => (value?.trim().length ?? 0) < minimum
          ? 'Preencha $label correctamente.'
          : null,
    ),
  );

  @override
  void dispose() {
    _documents.clear();
    _uploadedPaths.clear();
    _plate.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Cadastro de entregador'),
      actions: [
        IconButton(
          tooltip: 'Meu perfil',
          icon: const Icon(Icons.account_circle_outlined),
          onPressed: _busy || _loading ? null : _editProfile,
        ),
        const LogoutButton(),
      ],
    ),
    body: _loading
        ? const Center(child: CircularProgressIndicator())
        : ListView(
            padding: const EdgeInsets.all(24),
            children: [
              if (_error != null) ...[
                Text(_error!),
                TextButton(
                  onPressed: _busy ? null : _load,
                  child: const Text('Consultar cadastro novamente'),
                ),
              ],
              if (_driver?['approval_status'] == 'pending' && _submitted) ...[
                const Icon(Icons.hourglass_top, size: 56),
                const Text('Cadastro enviado para aprovação'),
                const Text(
                  'A equipa vai verificar os seus dados e documentos. Poderá aceitar entregas depois da aprovação.',
                ),
                FilledButton(
                  onPressed: _busy ? null : _load,
                  child: const Text('Verificar aprovação'),
                ),
              ] else if (_driver?['approval_status'] != 'approved' &&
                  !_accepting) ...[
                const Text(
                  'O cadastro de entregadores está temporariamente indisponível.',
                ),
                TextButton(
                  onPressed: _busy ? null : _load,
                  child: const Text('Verificar disponibilidade'),
                ),
              ] else if (_driver?['approval_status'] != 'approved') ...[
                if (_driver?['approval_status'] == 'pending')
                  const Text(
                    'Complete o cadastro com a data de nascimento e os documentos actualizados.',
                  ),
                if (_driver?['approval_status'] == 'rejected')
                  Text(
                    'Corrija o cadastro: ${_driver?['rejection_reason'] ?? 'Verifique os dados e documentos.'}',
                  ),
                Text('Passo ${_step + 1} de 3'),
                if (_step == 0)
                  Form(
                    key: _form,
                    child: Column(
                      children: [
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.account_circle_outlined),
                          title: Text(
                            _profileReady
                                ? 'Perfil completo'
                                : 'Completar perfil',
                          ),
                          subtitle: Text(
                            _profileReady
                                ? '$_name · $_phone'
                                : 'Nome, telefone e fotografia são obrigatórios.',
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: _busy ? null : _editProfile,
                        ),
                        FormField<DateTime>(
                          initialValue: _birthDate,
                          validator: (value) {
                            if (value == null)
                              return 'Indique a data de nascimento.';
                            if (!driverIsAdult(value, _serverDate!)) {
                              return 'É preciso ter pelo menos 18 anos para ser entregador.';
                            }
                            return null;
                          },
                          builder: (state) => ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.calendar_month),
                            title: const Text('Data de nascimento'),
                            subtitle: Text(
                              state.errorText ??
                                  (_birthDate == null
                                      ? 'Seleccionar no calendário'
                                      : MaterialLocalizations.of(
                                          context,
                                        ).formatMediumDate(_birthDate!)),
                            ),
                            onTap: _busy ? null : () => _selectBirthDate(state),
                          ),
                        ),
                        _field(_plate, 'Matrícula', 5),
                        DropdownButtonFormField<String>(
                          value: _vehicle,
                          decoration: const InputDecoration(
                            labelText: 'Veículo',
                          ),
                          items: const [
                            DropdownMenuItem(
                              value: 'car',
                              child: Text('Carro'),
                            ),
                            DropdownMenuItem(
                              value: 'van',
                              child: Text('Carrinha'),
                            ),
                            DropdownMenuItem(
                              value: 'tricycle',
                              child: Text('Triciclo'),
                            ),
                          ],
                          onChanged: _busy
                              ? null
                              : (value) {
                                  if (value != null)
                                    setState(() => _vehicle = value);
                                },
                        ),
                      ],
                    ),
                  ),
                if (_step == 1) ...[
                  const Text(
                    'Seleccione fotografias legíveis (JPEG, PNG ou WebP, até 15 MB). Só os administradores autorizados podem consultar os documentos para verificar o cadastro.',
                  ),
                  for (final entry in {
                    'bi': 'Bilhete de identidade',
                    if (driverRequiresLicence(_vehicle))
                      'licence': 'Carta de condução',
                    'vehicle': 'Documento do veículo',
                  }.entries)
                    ListTile(
                      title: Text(entry.value),
                      subtitle: Text(
                        _documents.containsKey(entry.key)
                            ? 'Seleccionado'
                            : 'Por seleccionar',
                      ),
                      trailing: IconButton(
                        icon: const Icon(Icons.upload_file),
                        tooltip: 'Seleccionar ${entry.value}',
                        onPressed: _busy
                            ? null
                            : () => _selectDocument(entry.key),
                      ),
                    ),
                ],
                if (_step == 2) ...[
                  const Text(
                    'Como começar a entregar',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                  ),
                  const Text(
                    '1. Aguarde a aprovação do cadastro.\n\n2. No painel Entregas, escolha a zona onde vai trabalhar.\n\n3. Autorize a localização e active a disponibilidade quando estiver pronto.\n\n4. Aceite um pedido e actualize o estado ao longo da entrega.\n\n5. Antes de concluir, verifique a válvula e o selo e registe a fotografia pedida.\n\n6. Desactive a disponibilidade quando terminar o trabalho.',
                  ),
                  CheckboxListTile(
                    value: _trained,
                    onChanged: _busy
                        ? null
                        : (value) => setState(() => _trained = value ?? false),
                    title: const Text(
                      'Li as instruções e compreendi o funcionamento das entregas.',
                    ),
                  ),
                ],
                if (_step > 0)
                  TextButton(
                    onPressed: _busy ? null : () => setState(() => _step--),
                    child: const Text('Voltar'),
                  ),
                FilledButton(
                  onPressed: _busy || (_step == 2 && !_trained) ? null : _next,
                  child: Text(
                    _busy
                        ? 'A guardar…'
                        : _step == 2
                        ? 'Enviar para aprovação'
                        : 'Continuar',
                  ),
                ),
              ],
            ],
          ),
  );
}
