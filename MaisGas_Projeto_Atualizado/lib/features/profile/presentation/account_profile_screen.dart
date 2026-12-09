import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/services/contact_profile_service.dart';
import '../../../shared/widgets/app_notice.dart';

Future<bool> openProfileEditor(BuildContext context) async =>
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const AccountProfileScreen()),
    ) ??
    false;

class ProfileAction extends StatelessWidget {
  const ProfileAction({super.key});

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Meu perfil',
    icon: const Icon(Icons.account_circle_outlined),
    onPressed: () => openProfileEditor(context),
  );
}

class AccountProfileScreen extends StatefulWidget {
  const AccountProfileScreen({super.key});

  @override
  State<AccountProfileScreen> createState() => _AccountProfileScreenState();
}

class _AccountProfileScreenState extends State<AccountProfileScreen> {
  final _service = ContactProfileService.instance;
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  ContactProfile? _profile;
  Uint8List? _oldPhoto;
  Uint8List? _newPhoto;
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final profile = await _service.load();
      if (!mounted) return;
      _name.text = profile.name;
      _phone.text = profile.phone;
      setState(() {
        _profile = profile;
        _loading = false;
      });
      final path = profile.avatarPath;
      if (path != null) {
        try {
          final photo = await _service.loadAvatar(path);
          if (mounted && _profile?.avatarPath == path)
            setState(() => _oldPhoto = photo);
        } catch (_) {
          // Other fields can still be edited on an unreliable connection.
        }
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Não foi possível carregar o perfil.';
          _loading = false;
        });
      }
    }
  }

  Future<void> _pick() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final photo = await ImagePicker().pickImage(source: ImageSource.gallery);
      if (photo == null) return;
      if (await photo.length() > 10 * 1024 * 1024)
        throw const FormatException('size');
      final prepared = await prepareProfilePhoto(await photo.readAsBytes());
      if (mounted) setState(() => _newPhoto = prepared);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'Não foi possível ler a fotografia. Escolha uma imagem JPG, PNG ou WebP com até 10 MB.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    if (_busy || !_form.currentState!.validate()) return;
    if (_profile?.avatarPath == null && _newPhoto == null) {
      setState(
        () => _error = 'Adicione uma fotografia de perfil para continuar.',
      );
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _service.save(
        name: _name.text,
        phone: _phone.text,
        previousPath: _profile?.avatarPath,
        newPhoto: _newPhoto,
      );
      if (!mounted) return;
      setState(() => _busy = false);
      AppNotice.show(context, 'Perfil guardado.', tone: AppNoticeTone.success);
      Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error =
              'Não foi possível guardar o perfil. Confira o número e, se necessário, escolha a fotografia novamente.';
        });
      }
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final photo = _newPhoto ?? _oldPhoto;
    final hasPhoto = _newPhoto != null || _profile?.avatarPath != null;
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(title: const Text('Meu perfil')),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: ListView(
                    padding: const EdgeInsets.all(24),
                    children: [
                      if (_error != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Semantics(
                            liveRegion: true,
                            child: Text(
                              _error!,
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.error,
                              ),
                            ),
                          ),
                        ),
                      if (_profile == null)
                        TextButton(
                          onPressed: _load,
                          child: const Text('Tentar novamente'),
                        )
                      else
                        Form(
                          key: _form,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Center(
                                child: CircleAvatar(
                                  radius: 44,
                                  foregroundImage: photo == null
                                      ? null
                                      : MemoryImage(photo),
                                  child: const Icon(
                                    Icons.person_outline,
                                    size: 40,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),
                              OutlinedButton.icon(
                                onPressed: _busy ? null : _pick,
                                icon: const Icon(Icons.add_a_photo_outlined),
                                label: Text(
                                  hasPhoto
                                      ? 'Alterar fotografia'
                                      : 'Adicionar fotografia',
                                ),
                              ),
                              const SizedBox(height: 12),
                              const Text(
                                'O nome, o telefone e uma fotografia nítida são obrigatórios. '
                                'O telefone e a fotografia são partilhados apenas com a outra '
                                'pessoa da entrega, depois da aceitação e enquanto o pedido estiver activo.',
                              ),
                              const SizedBox(height: 20),
                              TextFormField(
                                controller: _name,
                                enabled: !_busy,
                                textCapitalization: TextCapitalization.words,
                                autofillHints: const [AutofillHints.name],
                                decoration: const InputDecoration(
                                  labelText: 'Nome completo',
                                ),
                                validator: validateContactName,
                              ),
                              const SizedBox(height: 16),
                              TextFormField(
                                controller: _phone,
                                enabled: !_busy,
                                keyboardType: TextInputType.phone,
                                autofillHints: const [
                                  AutofillHints.telephoneNumber,
                                ],
                                decoration: const InputDecoration(
                                  labelText: 'Telefone angolano',
                                  helperText: 'Exemplo: +244 923 456 789',
                                ),
                                validator: (value) =>
                                    normalizeContactPhone(value ?? '') == null
                                    ? 'Indique um número angolano de 9 dígitos.'
                                    : null,
                              ),
                              const SizedBox(height: 24),
                              FilledButton(
                                onPressed: _busy ? null : _save,
                                child: Text(
                                  _busy ? 'Aguarde…' : 'Guardar perfil',
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}
