import 'admin_resumen.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/constants/app_colors.dart';

/// Gestion de cuentas autorizada en Supabase.
/// Los identificadores se usan solo internamente. La gestion muestra
/// etiquetas Cliente / Personal sin exponer roles tecnicos ni UID.
class AdminUsersScreen extends StatefulWidget {
  const AdminUsersScreen({super.key});

  @override
  State<AdminUsersScreen> createState() => _AdminUsersScreenState();
}

class _AdminUsersScreenState extends State<AdminUsersScreen> {
  late Future<List<_Persona>> _usuariosFuture;
  String _busqueda = '';
  int _indicadorRol = 0;
  String? _cuentaEnProceso;

  @override
  void initState() {
    super.initState();
    _usuariosFuture = _consultarUsuarios();
  }

  Future<List<_Persona>> _consultarUsuarios() async {
    final cliente = Supabase.instance.client;
    if (cliente.auth.currentSession == null) {
      throw StateError('No hay una sesion activa.');
    }

    // La funcion SQL comprueba que solo pueda consultar un administrador.
    final respuesta = await cliente.rpc('admin_listar_usuarios_detalle');
    if (respuesta is! List) {
      throw StateError('La consulta no devolvio una lista.');
    }

    return respuesta.map<_Persona>((fila) {
      return _Persona.fromJson(Map<String, dynamic>.from(fila as Map));
    }).toList();
  }

  Future<void> _actualizar() async {
    final nuevaConsulta = _consultarUsuarios();
    if (!mounted) return;
    setState(() {
      _usuariosFuture = nuevaConsulta;
    });
    try {
      await nuevaConsulta;
    } catch (error) {
      debugPrint('Error al consultar cuentas: $error');
    }
  }

  bool _esCuentaActual(_Persona persona) {
    final idActual = Supabase.instance.client.auth.currentUser?.id;
    return idActual != null && persona.id == idActual;
  }

  Future<void> _mostrarOpciones(_Persona persona) async {
    if (_cuentaEnProceso != null ||
        persona.id.isEmpty ||
        _esCuentaActual(persona) ||
        persona.tipoAcceso == 'Cuenta protegida' ||
        persona.tipoAcceso == 'Sin acceso definido') {
      return;
    }

    final habilitar = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Text(
                  persona.nombreCompleto,
                  style: Theme.of(ctx).textTheme.titleMedium,
                ),
              ),
              if (persona.tipoAcceso == 'Cliente')
                ListTile(
                  leading: Icon(Icons.verified_user_outlined,
                      color: AppColors.primaryOf(ctx)),
                  title: const Text('Habilitar acceso de personal'),
                  subtitle: const Text('Permitir tareas de la cafetería'),
                  onTap: () => Navigator.of(ctx).pop(true),
                ),
              if (persona.tipoAcceso == 'Personal')
                ListTile(
                  leading: const Icon(Icons.person_remove_alt_1_outlined),
                  title: const Text('Quitar acceso de personal'),
                  subtitle: const Text('Dejar acceso únicamente a compras'),
                  onTap: () => Navigator.of(ctx).pop(false),
                ),
            ],
          ),
        ),
      ),
    );

    if (!mounted || habilitar == null) return;

    final pregunta = habilitar
        ? '¿Permitir que ${persona.nombreCompleto} gestione tareas de la cafetería?'
        : '¿Quitar a ${persona.nombreCompleto} el acceso a las tareas de la cafetería?';

    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Confirmar cambio de acceso'),
        content: Text(pregunta),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Confirmar'),
          ),
        ],
      ),
    );

    if (!mounted || confirmar != true) return;
    await _configurarPersonal(persona, habilitar);
  }

  Future<void> _configurarPersonal(_Persona persona, bool habilitar) async {
    if (_cuentaEnProceso != null) return;
    setState(() => _cuentaEnProceso = persona.id);

    try {
      final cliente = Supabase.instance.client;
      if (cliente.auth.currentSession == null) {
        throw StateError('No hay una sesion activa.');
      }

      // La funcion SQL controla los privilegios y protege la cuenta
      // administradora. No modificamos user_roles desde el cliente.
      await cliente.rpc(
        'admin_configurar_personal',
        params: {
          'p_usuario_id': persona.id,
          'p_habilitar': habilitar,
        },
      );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(habilitar
              ? 'Acceso de personal habilitado.'
              : 'Acceso de personal retirado.'),
          backgroundColor: AppColors.success,
        ),
      );
      await _actualizar();
    } catch (error) {
      // El detalle tecnico se conserva en la consola y no en pantalla.
      debugPrint('Error al configurar acceso de personal: $error');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No fue posible actualizar el acceso. '
              'Revisa los permisos o si la cuenta está protegida.'),
          backgroundColor: AppColors.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _cuentaEnProceso = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Usuarios y personal'),
        actions: [
          IconButton(
            onPressed: _cuentaEnProceso == null ? _actualizar : null,
            tooltip: 'Actualizar lista',
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 20, 18, 12),
              child: TextField(
                onChanged: (valor) =>
                    setState(() => _busqueda = valor.trim().toLowerCase()),
                textInputAction: TextInputAction.search,
                decoration: const InputDecoration(
                  labelText: 'Buscar personas',
                  hintText: 'Nombre o correo electrónico',
                  prefixIcon: Icon(Icons.search),
                ),
              ),
            ),
            Expanded(
              child: FutureBuilder<List<_Persona>>(
                future: _usuariosFuture,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  if (snapshot.hasError) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.lock_outline,
                                color: AppColors.primaryOf(context), size: 46),
                            const SizedBox(height: 14),
                            const Text(
                              'No pudimos consultar las cuentas.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 17),
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'Comprueba tu conexión y que la cuenta tenga acceso autorizado.',
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 16),
                            ElevatedButton(
                              onPressed: _actualizar,
                              child: const Text('Volver a intentar'),
                            ),
                          ],
                        ),
                      ),
                    );
                  }

                  final todos = snapshot.data ?? <_Persona>[];
                  final filtrados = todos.where((persona) {
                    final coincideBusqueda = persona.nombreCompleto
                            .toLowerCase()
                            .contains(_busqueda) ||
                        persona.correo.toLowerCase().contains(_busqueda);

                    final coincideRol = switch (_indicadorRol) {
                      1 => persona.tipoAcceso == 'Cliente',
                      2 => persona.tipoAcceso == 'Personal',
                      3 => persona.tipoAcceso == 'Cuenta protegida',
                      _ => true,
                    };

                    return coincideBusqueda && coincideRol;
                  }).toList();

                  return RefreshIndicator(
                    onRefresh: _actualizar,
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
                      children: [
                        AdminResumen(
                          indicadorSeleccionado: _indicadorRol,
                          onIndicadorSeleccionado: (index) {
                            setState(() {
                              _indicadorRol = index;
                            });
                          },
                          titulo: 'Gestión de usuarios',
                          subtitulo: 'Administración de cuentas y permisos',
                          descripcion: '${todos.length} cuentas registradas',
                          icono: Icons.people_outline,
                          indicadores: [
                            (
                              'Total de usuarios',
                              todos.length,
                              Icons.groups_outlined,
                              AppColors.primaryOf(context),
                            ),
                            (
                              'Clientes',
                              todos
                                  .where(
                                    (p) => p.tipoAcceso == 'Cliente',
                                  )
                                  .length,
                              Icons.person_outline,
                              AppColors.infoOf(context),
                            ),
                            (
                              'Trabajadores',
                              todos
                                  .where(
                                    (p) => p.tipoAcceso == 'Personal',
                                  )
                                  .length,
                              Icons.badge_outlined,
                              AppColors.warningOf(context),
                            ),
                            (
                              'Administrador',
                              todos
                                  .where(
                                    (p) => p.tipoAcceso == 'Cuenta protegida',
                                  )
                                  .length,
                              Icons.admin_panel_settings_outlined,
                              AppColors.successOf(context),
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),
                        Text(
                          '${filtrados.length} de ${todos.length} cuentas registradas',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: AppColors.textSecondaryOf(context),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '${todos.length} ${todos.length == 1 ? 'cuenta registrada' : 'cuentas registradas'}',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: AppColors.textSecondaryOf(context),
                          ),
                        ),
                        const SizedBox(height: 12),
                        if (filtrados.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 60),
                            child: Column(
                              children: [
                                Icon(Icons.person_search_outlined,
                                    color: AppColors.primaryOf(context),
                                    size: 48),
                                const SizedBox(height: 12),
                                Text(
                                  todos.isEmpty
                                      ? 'Todavía no hay cuentas registradas.'
                                      : 'No encontramos coincidencias.',
                                  textAlign: TextAlign.center,
                                ),
                              ],
                            ),
                          )
                        else
                          for (final persona in filtrados)
                            Card(
                              color: AppColors.surfaceOf(context),
                              elevation: 0,
                              margin: const EdgeInsets.only(bottom: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                                side: BorderSide(
                                  color: AppColors.dividerOf(context),
                                ),
                              ),
                              child: ListTile(
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 8,
                                ),
                                leading: CircleAvatar(
                                  radius: 23,
                                  backgroundColor:
                                      persona.colorRolOf(context).withValues(
                                    alpha: 0.14,
                                  ),
                                  child: Text(
                                    persona.nombre.isEmpty
                                        ? '?'
                                        : (persona.nombre.substring(0, 1) +
                                                (persona.apellidos.isEmpty
                                                    ? ''
                                                    : persona.apellidos
                                                        .substring(0, 1)))
                                            .toUpperCase(),
                                    style: TextStyle(
                                      color: persona.colorRolOf(context),
                                      fontWeight: FontWeight.bold,
                                      fontSize: 16,
                                    ),
                                  ),
                                ),
                                title: Text(
                                  persona.nombreCompleto,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600),
                                ),
                                subtitle: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const SizedBox(height: 4),
                                    Text(persona.correo),
                                    if (persona.fechaRegistro != null) ...[
                                      const SizedBox(height: 3),
                                      Text(
                                        'Registro: ${DateFormat('dd/MM/yyyy').format(persona.fechaRegistro!.toLocal())}',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: AppColors.textSecondaryOf(
                                              context),
                                        ),
                                      ),
                                    ],
                                    const SizedBox(height: 8),
                                    Align(
                                      alignment: Alignment.centerLeft,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 6,
                                        ),
                                        decoration: BoxDecoration(
                                          color: persona
                                              .colorRolOf(context)
                                              .withValues(alpha: 0.14),
                                          borderRadius:
                                              BorderRadius.circular(20),
                                          border: Border.all(
                                            color: persona
                                                .colorRolOf(context)
                                                .withValues(alpha: 0.28),
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              persona.iconoRol,
                                              size: 14,
                                              color:
                                                  persona.colorRolOf(context),
                                            ),
                                            const SizedBox(width: 5),
                                            Text(
                                              persona.etiquetaRol,
                                              style: TextStyle(
                                                color:
                                                    persona.colorRolOf(context),
                                                fontSize: 12,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                trailing: _esCuentaActual(persona) ||
                                        persona.tipoAcceso ==
                                            'Cuenta protegida' ||
                                        persona.tipoAcceso ==
                                            'Sin acceso definido'
                                    ? null
                                    : IconButton(
                                        tooltip: 'Opciones de acceso',
                                        onPressed: _cuentaEnProceso == null &&
                                                persona.id.isNotEmpty
                                            ? () => _mostrarOpciones(persona)
                                            : null,
                                        icon: _cuentaEnProceso == persona.id
                                            ? const SizedBox(
                                                width: 20,
                                                height: 20,
                                                child:
                                                    CircularProgressIndicator(
                                                        strokeWidth: 2),
                                              )
                                            : const Icon(Icons.more_vert),
                                      ),
                              ),
                            ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Persona {
  final String id; // Solo para operaciones RPC. Nunca se imprime en la vista.
  final String nombre;
  final String apellidos;
  final String correo;
  final String tipoAcceso;
  final DateTime? fechaRegistro;

  const _Persona({
    required this.id,
    required this.nombre,
    required this.apellidos,
    required this.correo,
    required this.tipoAcceso,
    required this.fechaRegistro,
  });

  factory _Persona.fromJson(Map<String, dynamic> json) {
    return _Persona(
      id: (json['usuario_id'] as String? ?? '').trim(),
      nombre: (json['nombre'] as String? ?? '').trim(),
      apellidos: (json['apellidos'] as String? ?? '').trim(),
      correo: (json['correo'] as String? ?? '').trim(),
      tipoAcceso:
          (json['tipo_acceso'] as String? ?? 'Sin acceso definido').trim(),
      fechaRegistro:
          DateTime.tryParse(json['fecha_registro']?.toString() ?? ''),
    );
  }
  Color colorRolOf(BuildContext context) {
    return switch (tipoAcceso) {
      'Personal' => AppColors.warningOf(context),
      'Cuenta protegida' => AppColors.successOf(context),
      'Cliente' => AppColors.infoOf(context),
      _ => AppColors.textSecondaryOf(context),
    };
  }

  IconData get iconoRol {
    return switch (tipoAcceso) {
      'Personal' => Icons.badge_outlined,
      'Cuenta protegida' => Icons.admin_panel_settings_outlined,
      'Cliente' => Icons.person_outline,
      _ => Icons.help_outline,
    };
  }

  String get etiquetaRol {
    return switch (tipoAcceso) {
      'Personal' => 'Empleado',
      'Cuenta protegida' => 'Administrador',
      _ => tipoAcceso,
    };
  }

  String get nombreCompleto {
    final completo = '$nombre $apellidos'.trim();
    return completo.isEmpty ? 'Nombre pendiente de completar' : completo;
  }
}
