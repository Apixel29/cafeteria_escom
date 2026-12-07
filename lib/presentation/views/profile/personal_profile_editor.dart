import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../viewmodels/auth_viewmodel.dart';
import '../../widgets/photo_selector.dart';

class PersonalProfileEditor extends ConsumerStatefulWidget {
  const PersonalProfileEditor({super.key});
  @override
  ConsumerState<PersonalProfileEditor> createState() =>
      _PersonalProfileEditorState();
}

class _PersonalProfileEditorState extends ConsumerState<PersonalProfileEditor> {
  final _form = GlobalKey<FormState>();
  final _nombre = TextEditingController();
  final _apellidos = TextEditingController();
  final _client = Supabase.instance.client;
  bool _loading = true;
  bool _saving = false;
  String? _error;
  String? _uid;
  String _url = '';
  String _originalUrl = '';
  DateTime? _birthday;
  SelectedPhoto? _photo;
  static const _avatars = [
    'https://api.dicebear.com/7.x/bottts/png?seed=escom1',
    'https://api.dicebear.com/7.x/bottts/png?seed=ipn2',
    'https://api.dicebear.com/7.x/bottts/png?seed=huelum3',
    'https://api.dicebear.com/7.x/bottts/png?seed=burroblanco',
    'https://api.dicebear.com/7.x/bottts/png?seed=ingeniero',
  ];
  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _nombre.dispose();
    _apellidos.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final uid = _client.auth.currentUser?.id;
      if (uid == null) throw StateError('Inicia sesión.');
      final p = await _client
          .from('profiles')
          .select('nombre, apellidos, avatar_url, fecha_nacimiento')
          .eq('id', uid)
          .single();
      if (!mounted) return;
      setState(() {
        _uid = uid;
        _nombre.text = (p['nombre'] ?? '').toString();
        _apellidos.text = (p['apellidos'] ?? '').toString();
        _url = (p['avatar_url'] ?? '').toString();
        _originalUrl = _url;
        _birthday = DateTime.tryParse((p['fecha_nacimiento'] ?? '').toString());
        _loading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = 'No se pudo cargar tu perfil.';
        });
      }
    }
  }

  Future<void> _date() async {
    final now = DateTime.now();
    final date = await showDatePicker(
        context: context,
        initialDate: _birthday ?? DateTime(now.year - 20, now.month, 1),
        firstDate: DateTime(1900),
        lastDate: now);
    if (date != null && mounted) setState(() => _birthday = date);
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    final uid = _uid;
    if (uid == null || _client.auth.currentUser?.id != uid) return;
    setState(() => _saving = true);
    try {
      final url =
          _photo == null ? _url : await _photo!.upload('fotos-perfiles');
      if (_client.auth.currentUser?.id != uid) {
        throw StateError('Sesión cambiada.');
      }
      await _client
          .from('profiles')
          .update({
            'nombre': _nombre.text.trim(),
            'apellidos': _apellidos.text.trim(),
            'avatar_url': url,
            'fecha_nacimiento': _birthday == null
                ? null
                : DateFormat('yyyy-MM-dd').format(_birthday!),
          })
          .eq('id', uid)
          .select('id')
          .single();
      if (_originalUrl != url) {
        try {
          await SelectedPhoto.removePrevious('fotos-perfiles', _originalUrl);
        } catch (_) {
          // El perfil ya se guardó. No revertir por un fallo de limpieza.
          debugPrint('No se pudo limpiar la fotografía anterior.');
        }
      }
      if (!mounted) return;
      await ref.read(authViewModelProvider.notifier).checkStatus();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Perfil actualizado.')));
      context.pop();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content:
                Text('No se pudo guardar el perfil. Intenta nuevamente.')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String? _validar(String? value) => (value ?? '').trim().length < 2
      ? 'Escribe al menos dos caracteres'
      : null;
  @override
  Widget build(BuildContext context) {
    return Scaffold(
        appBar: AppBar(title: const Text('Editar perfil')),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? Center(child: Text(_error!))
                : SafeArea(
                    child: Form(
                        key: _form,
                        child: ListView(
                            padding: const EdgeInsets.all(20),
                            children: [
                              PhotoSelector(
                                  photo: _photo,
                                  url: _url,
                                  enabled: !_saving,
                                  onChanged: (photo) => setState(() {
                                        _photo = photo;
                                        _url = '';
                                      })),
                              const Text(
                                  'Las fotos subidas pueden verse por quien tenga su enlace. Puedes usar un avatar en lugar de una foto personal.'),
                              const SizedBox(height: 16),
                              const Text('Avatares predeterminados'),
                              const SizedBox(height: 8),
                              Wrap(spacing: 8, runSpacing: 8, children: [
                                for (final avatar in _avatars)
                                  InkWell(
                                      onTap: _saving
                                          ? null
                                          : () => setState(() {
                                                _url = avatar;
                                                _photo = null;
                                              }),
                                      child: CircleAvatar(
                                          radius: 27,
                                          backgroundColor: _url == avatar
                                              ? Theme.of(context)
                                                  .colorScheme
                                                  .primary
                                              : null,
                                          child: CircleAvatar(
                                              radius: 24,
                                              backgroundImage:
                                                  NetworkImage(avatar))))
                              ]),
                              const SizedBox(height: 20),
                              TextFormField(
                                  controller: _nombre,
                                  enabled: !_saving,
                                  validator: _validar,
                                  textCapitalization: TextCapitalization.words,
                                  decoration: const InputDecoration(
                                      labelText: 'Nombre(s)',
                                      prefixIcon: Icon(Icons.person_outline))),
                              const SizedBox(height: 12),
                              TextFormField(
                                  controller: _apellidos,
                                  enabled: !_saving,
                                  validator: _validar,
                                  textCapitalization: TextCapitalization.words,
                                  decoration: const InputDecoration(
                                      labelText: 'Apellidos',
                                      prefixIcon: Icon(Icons.person_outline))),
                              const SizedBox(height: 12),
                              ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  leading: const Icon(Icons.cake_outlined),
                                  title: const Text(
                                      'Fecha de nacimiento (opcional)'),
                                  subtitle: Text(_birthday == null
                                      ? 'Sin registrar'
                                      : DateFormat('dd/MM/yyyy')
                                          .format(_birthday!)),
                                  onTap: _saving ? null : _date,
                                  trailing: _birthday == null
                                      ? const Icon(Icons.calendar_today)
                                      : IconButton(
                                          tooltip: 'Quitar fecha',
                                          onPressed: _saving
                                              ? null
                                              : () => setState(
                                                  () => _birthday = null),
                                          icon: const Icon(Icons.close))),
                              const SizedBox(height: 24),
                              FilledButton.icon(
                                  onPressed: _saving ? null : _save,
                                  icon: const Icon(Icons.save_outlined),
                                  label: Text(_saving
                                      ? 'Guardando...'
                                      : 'Guardar cambios')),
                            ]))));
  }
}
