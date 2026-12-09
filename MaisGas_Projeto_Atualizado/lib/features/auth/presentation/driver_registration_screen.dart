import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/services/contact_profile_service.dart';
import '../../../core/services/driver_document_photo.dart';
import '../../../shared/widgets/logout_button.dart';
import '../../home/presentation/vendor_main_screen.dart';
import '../../profile/presentation/account_profile_screen.dart';
import 'driver_approval_pending_panel.dart';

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
  final _identity = TextEditingController();
  final _plate = TextEditingController();
  final _documents = <String, String>{};
  final _client = Supabase.instance.client;
  int _step = 0;
  String _vehicle = 'car';
  bool _trained = false;
  bool _busy = false;
  bool _loading = true;
  bool _checkingApproval = false;
  String? _approvalFeedback;
  String? _uploadingKind;
  String? _photoError;
  String? _error;
  Map<String, dynamic>? _driver;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<Map<String, dynamic>?> _readDriver(String id) => _client
      .from('drivers')
      .select('approval_status,rejection_reason')
      .eq('id', id)
      .maybeSingle();

  void _openDriverPanel() {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const VendorMainScreen()),
    );
  }

  Future<void> _refreshApproval() async {
    if (_checkingApproval) return;
    setState(() {
      _checkingApproval = true;
      _approvalFeedback = null;
    });
    final animationTime = Future<void>.delayed(
      MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 400),
    );
    try {
      final user = _client.auth.currentUser;
      if (user == null) throw const AuthException('Sessão necessária.');
      final driver = await _readDriver(
        user.id,
      ).timeout(const Duration(seconds: 12));
      await animationTime;
      if (!mounted || _client.auth.currentUser?.id != user.id) return;
      final status = driver?['approval_status'];
      setState(() {
        _driver = driver;
        _approvalFeedback = status == 'pending'
            ? 'Consulta concluída: o cadastro continua em análise.'
            : null;
        if (driver == null || status == 'rejected') _step = 0;
        _error = driver == null
            ? 'Não encontramos um cadastro em análise. Verifique os seus dados.'
            : null;
      });
      if (status == 'approved') _openDriverPanel();
    } catch (_) {
      await animationTime;
      if (mounted) {
        setState(
          () => _approvalFeedback =
              'Não foi possível verificar agora. Confirme a ligação e tente novamente.',
        );
      }
    } finally {
      if (mounted) setState(() => _checkingApproval = false);
    }
  }

  Future<void> _load() async {
    try {
      final id = _client.auth.currentUser!.id;
      final profile = await ContactProfileService.instance.load();
      final profileReady = await ContactProfileService.instance.isComplete();
      final driver = await _readDriver(id);
      if (!mounted) return;
      _name = profile.name;
      _phone = profile.phone;
      setState(() {
        _driver = driver;
        _profileReady = profileReady;
        _loading = false;
        _error = null;
      });
      if (driver?['approval_status'] == 'approved') {
        _openDriverPanel();
      }
    } catch (_) {
      if (mounted)
        setState(() {
          _loading = false;
          _error = 'Não foi possível consultar o cadastro. Tente novamente.';
        });
    }
  }

  Future<void> _upload(String kind) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _uploadingKind = kind;
      _photoError = null;
    });
    try {
      final user = _client.auth.currentUser;
      if (user == null) throw const AuthException('Sessão necessária.');
      final file = await ImagePicker().pickImage(source: ImageSource.gallery);
      if (file == null || !mounted) return;
      if (await file.length() > maxDriverDocumentSelectionBytes) {
        throw const FormatException('driver_photo_size');
      }
      final bytes = await prepareDriverDocumentPhoto(await file.readAsBytes());
      if (!mounted) return;
      final path = driverDocumentPath(
        user.id,
        DateTime.now().microsecondsSinceEpoch,
        kind,
      );
      await _client.storage
          .from(driverDocumentBucket)
          .uploadBinary(
            path,
            bytes,
            fileOptions: const FileOptions(
              contentType: driverDocumentMimeType,
              cacheControl: '0',
            ),
          );
      if (mounted) setState(() => _documents[kind] = path);
    } catch (error) {
      if (!mounted) return;
      final message = switch (error) {
        AuthException() =>
          'A sessão terminou. Volte a entrar e tente enviar a fotografia.',
        FormatException(message: 'driver_photo_size') =>
          'A imagem é demasiado grande. Escolha uma fotografia com até 25 MB ou tire outra.',
        FormatException(message: 'driver_photo_dimensions') =>
          'Escolha uma fotografia legível, sem cortes e com tamanho normal.',
        FormatException() =>
          'Não foi possível ler a imagem. Experimente uma fotografia JPG, PNG ou WebP.',
        _ =>
          'Não foi possível enviar a fotografia. Verifique a ligação e tente novamente.',
      };
      setState(() => _photoError = message);
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _uploadingKind = null;
        });
      }
    }
  }

  Future<void> _editProfile() async {
    final saved = await openProfileEditor(context);
    if (saved && mounted) await _load();
  }

  Future<void> _next() async {
    if (!_profileReady) {
      setState(
        () => _error =
            'Complete o nome, o telefone e a fotografia de perfil para continuar.',
      );
      return;
    }
    if (_step == 0 && !_form.currentState!.validate()) return;
    if (_step == 1 && _documents.length != 3) {
      setState(() => _error = 'Envie os três documentos para continuar.');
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
      await _client.rpc(
        'submit_driver_application',
        params: {
          'p_name': _name.trim(),
          'p_phone': _phone.trim(),
          'p_plate': _plate.text.trim(),
          'p_vehicle': _vehicle,
          'p_identity': _identity.text.trim(),
          'p_bi_path': _documents['bi'],
          'p_licence_path': _documents['licence'],
          'p_vehicle_path': _documents['vehicle'],
          'p_training': _trained,
        },
      );
      await _load();
    } catch (error) {
      if (mounted)
        setState(
          () => _error = isIncompleteContactProfile(error)
              ? 'Complete a fotografia e o telefone do perfil e tente novamente.'
              : 'Não foi possível enviar o cadastro. Os documentos enviados continuam seleccionados. Tente novamente.',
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
    for (final controller in [_identity, _plate]) {
      controller.dispose();
    }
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
              if (_driver?['approval_status'] == 'pending') ...[
                DriverApprovalPendingPanel(
                  checking: _checkingApproval,
                  feedback: _approvalFeedback,
                  onCheck: _refreshApproval,
                ),
              ] else if (_driver?['approval_status'] != 'approved') ...[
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
                        _field(_identity, 'Número do BI', 6),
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
                          onChanged: (value) {
                            if (value != null) setState(() => _vehicle = value);
                          },
                        ),
                      ],
                    ),
                  ),
                if (_step == 1) ...[
                  const Text(
                    'Envie imagens legíveis em JPG, PNG ou WebP. As fotografias são ajustadas antes do envio e ficam privadas.',
                  ),
                  if (_photoError != null)
                    Semantics(liveRegion: true, child: Text(_photoError!)),
                  for (final entry in {
                    'bi': 'Bilhete de identidade',
                    'licence': 'Carta de condução',
                    'vehicle': 'Documento do veículo',
                  }.entries)
                    ListTile(
                      title: Text(entry.value),
                      subtitle: Text(
                        _uploadingKind == entry.key
                            ? 'A preparar e enviar…'
                            : _documents.containsKey(entry.key)
                            ? 'Enviado'
                            : 'Por enviar',
                      ),
                      trailing: IconButton(
                        tooltip: _documents.containsKey(entry.key)
                            ? 'Substituir fotografia'
                            : 'Escolher fotografia',
                        icon: const Icon(Icons.upload_file),
                        onPressed: _busy ? null : () => _upload(entry.key),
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
