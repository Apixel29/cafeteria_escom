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
        !['Cliente', 'Personal'].contains(persona.tipoAcceso)) {
      return;
    }

    final opcion = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(24),
        ),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Administrar usuario',
                  style: Theme.of(ctx).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
                const SizedBox(height: 6),
                Text(
                  persona.nombreCompleto,
                  style: TextStyle(
                    color: AppColors.textSecondaryOf(ctx),
                  ),
                ),
                const SizedBox(height: 20),
                ListTile(
                  leading: CircleAvatar(
                    backgroundColor:
                        AppColors.primaryOf(ctx).withValues(alpha: 0.12),
                    child: Icon(
                      Icons.manage_accounts_outlined,
                      color: AppColors.primaryOf(ctx),
                    ),
                  ),
                  title: const Text('Editar usuario'),
                  subtitle: const Text(
                    'Modificar datos personales y rol',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(ctx).pop('editar'),
                ),
                const Divider(),
                ListTile(
                  leading: CircleAvatar(
                    backgroundColor:
                        AppColors.errorOf(ctx).withValues(alpha: 0.12),
                    child: Icon(
                      Icons.delete_outline,
                      color: AppColors.errorOf(ctx),
                    ),
                  ),
                  title: Text(
                    'Eliminar usuario',
                    style: TextStyle(
                      color: AppColors.errorOf(ctx),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: const Text(
                    'Eliminar permanentemente la cuenta',
                  ),
                  trailing: Icon(
                    Icons.chevron_right,
                    color: AppColors.errorOf(ctx),
                  ),
                  onTap: () => Navigator.of(ctx).pop('eliminar'),
                ),
              ],
            ),
          ),
        );
      },
    );

    if (!mounted || _cuentaEnProceso != null) return;

    switch (opcion) {
      case 'editar':
        await _editarPerfil(persona);
        break;

      case 'eliminar':
        await _eliminarUsuario(persona);
        break;
    }
  }

  Future<void> _crearUsuario() async {
    if (_cuentaEnProceso != null) return;

    final formKey = GlobalKey<FormState>();

    String nombre = '';
    String apellidos = '';
    String correo = '';
    String rol = 'cliente';

    final datos = await showDialog<(String, String, String, String)>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, actualizarDialogo) {
          return AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
            ),
            icon: Icon(
              Icons.person_add_alt_1,
              color: AppColors.primaryOf(context),
              size: 36,
            ),
            title: const Text('Crear usuario'),
            content: SizedBox(
              width: 400,
              child: SingleChildScrollView(
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Registra una nueva cuenta y envía '
                        'una invitación por correo electrónico.',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                      const SizedBox(height: 20),

                      // Nombre.
                      TextFormField(
                        textCapitalization: TextCapitalization.words,
                        textInputAction: TextInputAction.next,
                        maxLength: 100,
                        decoration: const InputDecoration(
                          labelText: 'Nombre(s)',
                          prefixIcon: Icon(Icons.person_outline),
                          counterText: '',
                        ),
                        validator: (valor) {
                          if ((valor ?? '').trim().length < 2) {
                            return 'Ingresa un nombre válido';
                          }
                          return null;
                        },
                        onSaved: (valor) {
                          nombre = (valor ?? '').trim();
                        },
                      ),
                      const SizedBox(height: 16),

                      // Apellidos.
                      TextFormField(
                        textCapitalization: TextCapitalization.words,
                        textInputAction: TextInputAction.next,
                        maxLength: 150,
                        decoration: const InputDecoration(
                          labelText: 'Apellidos',
                          prefixIcon: Icon(Icons.badge_outlined),
                          counterText: '',
                        ),
                        validator: (valor) {
                          if ((valor ?? '').trim().length < 2) {
                            return 'Ingresa apellidos válidos';
                          }
                          return null;
                        },
                        onSaved: (valor) {
                          apellidos = (valor ?? '').trim();
                        },
                      ),
                      const SizedBox(height: 16),

                      // Correo electrónico.
                      TextFormField(
                        keyboardType: TextInputType.emailAddress,
                        autocorrect: false,
                        maxLength: 254,
                        decoration: const InputDecoration(
                          labelText: 'Correo electrónico',
                          prefixIcon: Icon(Icons.email_outlined),
                          counterText: '',
                        ),
                        validator: (valor) {
                          final email = (valor ?? '').trim();

                          if (!RegExp(
                            r'^[^\s@]+@[^\s@]+\.[^\s@]+$',
                          ).hasMatch(email)) {
                            return 'Ingresa un correo válido';
                          }

                          return null;
                        },
                        onSaved: (valor) {
                          correo = (valor ?? '').trim().toLowerCase();
                        },
                      ),
                      const SizedBox(height: 20),

                      const Text(
                        'Tipo de cuenta',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Selector de roles.
                      for (final opcion in [
                        (
                          'cliente',
                          'Cliente',
                          'Acceso al menú y compras',
                          Icons.person_outline,
                          AppColors.infoOf(context),
                        ),
                        (
                          'trabajador',
                          'Empleado',
                          'Gestión de pedidos y entregas',
                          Icons.badge_outlined,
                          AppColors.warningOf(context),
                        ),
                      ])
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Material(
                            color: rol == opcion.$1
                                ? opcion.$5.withValues(alpha: 0.10)
                                : AppColors.surfaceOf(context),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                              side: BorderSide(
                                color: rol == opcion.$1
                                    ? opcion.$5
                                    : AppColors.dividerOf(context),
                                width: rol == opcion.$1 ? 1.8 : 1,
                              ),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap: () {
                                actualizarDialogo(() {
                                  rol = opcion.$1;
                                });
                              },
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Row(
                                  children: [
                                    Icon(
                                      opcion.$4,
                                      color: opcion.$5,
                                      size: 26,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            opcion.$2,
                                            style: TextStyle(
                                              color: opcion.$5,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            opcion.$3,
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: AppColors.textSecondaryOf(
                                                context,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Icon(
                                      rol == opcion.$1
                                          ? Icons.check_circle
                                          : Icons.radio_button_unchecked,
                                      color: rol == opcion.$1
                                          ? opcion.$5
                                          : AppColors.textSecondaryOf(context),
                                      size: 22,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),

                      const SizedBox(height: 12),

                      // Información sobre la invitación.
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color:
                              AppColors.infoOf(context).withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.info_outline,
                              color: AppColors.infoOf(context),
                            ),
                            const SizedBox(width: 10),
                            const Expanded(
                              child: Text(
                                'El usuario recibirá una invitación '
                                'para activar su cuenta y establecer '
                                'su propia contraseña.',
                                style: TextStyle(fontSize: 12),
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
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Cancelar'),
              ),
              FilledButton.icon(
                onPressed: () {
                  final formulario = formKey.currentState;

                  if (formulario == null || !formulario.validate()) {
                    return;
                  }

                  formulario.save();

                  Navigator.of(ctx).pop(
                    (nombre, apellidos, correo, rol),
                  );
                },
                icon: const Icon(Icons.send_outlined),
                label: const Text('Enviar invitación'),
              ),
            ],
          );
        },
      ),
    );

    if (!mounted || datos == null || _cuentaEnProceso != null) {
      return;
    }

    await _enviarInvitacion(
      nombre: datos.$1,
      apellidos: datos.$2,
      correo: datos.$3,
      rol: datos.$4,
    );
  }

  Future<void> _enviarInvitacion({
    required String nombre,
    required String apellidos,
    required String correo,
    required String rol,
  }) async {
    if (_cuentaEnProceso != null) return;

    setState(() => _cuentaEnProceso = 'creando_usuario');

    bool exito = false;
    String mensaje = 'No fue posible completar la invitación.';

    try {
      final cliente = Supabase.instance.client;
      final sesion = cliente.auth.currentSession;

      if (sesion == null) {
        throw StateError('No hay una sesión activa.');
      }

      final respuesta = await cliente.functions.invoke(
        'admin-invitar-usuario',
        headers: {
          'Authorization': 'Bearer ${sesion.accessToken}',
        },
        body: {
          'nombre': nombre,
          'apellidos': apellidos,
          'correo': correo,
          'rol': rol,
        },
      );

      final resultado = respuesta.data;

      if (respuesta.status == 201 &&
          resultado is Map &&
          resultado['success'] == true) {
        exito = true;
        mensaje = 'Invitación enviada correctamente.';
      }
    } on FunctionException catch (error) {
      final detalle = error.details;

      if (detalle is Map && detalle['cuenta_creada'] == true) {
        mensaje = 'La cuenta fue creada, pero no se pudo '
            'configurar completamente. Revisa la lista de usuarios.';
      } else if (error.status == 409) {
        mensaje = 'Existe un conflicto con la cuenta. '
            'Revisa la lista antes de volver a intentarlo.';
      } else if (error.status == 401) {
        mensaje = 'Tu sesión no es válida. Inicia sesión nuevamente.';
      } else if (error.status == 403) {
        mensaje = 'No tienes permisos para crear usuarios.';
      } else if (error.status == 429) {
        mensaje = 'Se alcanzó el límite de solicitudes. '
            'Inténtalo más tarde.';
      } else if (error.status == 404) {
        mensaje = 'El servicio de invitaciones no está disponible.';
      } else {
        mensaje = 'No se pudo enviar la invitación. '
            'Revisa la configuración del servicio de correo.';
      }
    } catch (_) {
      mensaje = 'No se pudo confirmar la operación. '
          'Revisa tu conexión y la lista de usuarios antes de reintentar.';
    } finally {
      if (mounted) {
        setState(() => _cuentaEnProceso = null);
      }
    }

    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(mensaje),
        backgroundColor:
            exito ? AppColors.successOf(context) : AppColors.errorOf(context),
      ),
    );

    await _actualizar();
  }

  Future<void> _editarPerfil(_Persona persona) async {
    if (_cuentaEnProceso != null ||
        persona.id.isEmpty ||
        _esCuentaActual(persona) ||
        !['Cliente', 'Personal'].contains(persona.tipoAcceso)) {
      return;
    }

    final formKey = GlobalKey<FormState>();

    String nombre = persona.nombre;
    String apellidos = persona.apellidos;

    final rolOriginal =
        persona.tipoAcceso == 'Personal' ? 'trabajador' : 'cliente';

    String rol = rolOriginal;

    final datos = await showDialog<(String, String, String)>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
        ),
        icon: Icon(
          Icons.manage_accounts_outlined,
          color: AppColors.primaryOf(ctx),
          size: 36,
        ),
        title: const Text('Editar usuario'),
        content: SizedBox(
          width: 400,
          child: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Actualiza los datos personales de la cuenta.',
                    style: Theme.of(ctx).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 20),
                  TextFormField(
                    initialValue: persona.nombre,
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Nombre(s)',
                      prefixIcon: Icon(Icons.person_outline),
                    ),
                    validator: (valor) {
                      if ((valor ?? '').trim().length < 2) {
                        return 'Ingresa un nombre válido';
                      }
                      return null;
                    },
                    onSaved: (valor) {
                      nombre = (valor ?? '').trim();
                    },
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    initialValue: persona.apellidos,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      labelText: 'Apellidos',
                      prefixIcon: Icon(Icons.badge_outlined),
                    ),
                    validator: (valor) {
                      if ((valor ?? '').trim().length < 2) {
                        return 'Ingresa apellidos válidos';
                      }
                      return null;
                    },
                    onSaved: (valor) {
                      apellidos = (valor ?? '').trim();
                    },
                  ),
                  const SizedBox(height: 16),
                  InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Correo electrónico',
                      prefixIcon: Icon(Icons.email_outlined),
                      suffixIcon: Icon(Icons.lock_outline),
                    ),
                    child: Text(persona.correo),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'El correo electrónico está protegido.',
                    style: Theme.of(ctx).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    'Tipo de cuenta',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 12),
                  StatefulBuilder(
                    builder: (context, actualizarSelector) {
                      return Column(
                        children: [
                          for (final opcion in [
                            (
                              'cliente',
                              'Cliente',
                              'Acceso al menú y compras',
                              Icons.person_outline,
                              AppColors.infoOf(context),
                            ),
                            (
                              'trabajador',
                              'Empleado',
                              'Gestión de pedidos y entregas',
                              Icons.badge_outlined,
                              AppColors.warningOf(context),
                            ),
                          ])
                            Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: Material(
                                color: rol == opcion.$1
                                    ? opcion.$5.withValues(alpha: 0.10)
                                    : AppColors.surfaceOf(context),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                  side: BorderSide(
                                    color: rol == opcion.$1
                                        ? opcion.$5
                                        : AppColors.dividerOf(context),
                                    width: rol == opcion.$1 ? 1.8 : 1,
                                  ),
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: InkWell(
                                  onTap: () {
                                    actualizarSelector(() {
                                      rol = opcion.$1;
                                    });
                                  },
                                  child: Padding(
                                    padding: const EdgeInsets.all(12),
                                    child: Row(
                                      children: [
                                        Icon(
                                          opcion.$4,
                                          color: opcion.$5,
                                          size: 26,
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                opcion.$2,
                                                style: TextStyle(
                                                  color: opcion.$5,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                opcion.$3,
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  color:
                                                      AppColors.textSecondaryOf(
                                                    context,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Icon(
                                          rol == opcion.$1
                                              ? Icons.check_circle
                                              : Icons.radio_button_unchecked,
                                          color: rol == opcion.$1
                                              ? opcion.$5
                                              : AppColors.textSecondaryOf(
                                                  context,
                                                ),
                                          size: 22,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton.icon(
            onPressed: () {
              final formulario = formKey.currentState;

              if (formulario == null || !formulario.validate()) {
                return;
              }

              formulario.save();

              Navigator.of(ctx).pop((nombre, apellidos, rol));
            },
            icon: const Icon(Icons.save_outlined),
            label: const Text('Guardar cambios'),
          ),
        ],
      ),
    );

    if (!mounted || datos == null || _cuentaEnProceso != null) {
      return;
    }

    if (datos.$1 == persona.nombre &&
        datos.$2 == persona.apellidos &&
        datos.$3 == rolOriginal) {
      return;
    }

    setState(() => _cuentaEnProceso = persona.id);

    try {
      final cliente = Supabase.instance.client;

      if (cliente.auth.currentSession == null) {
        throw StateError('No hay una sesión activa.');
      }

      await cliente.rpc(
        'admin_actualizar_usuario',
        params: {
          'p_usuario_id': persona.id,
          'p_nombre': datos.$1,
          'p_apellidos': datos.$2,
          'p_rol': datos.$3,
        },
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Usuario actualizado correctamente.'),
          backgroundColor: AppColors.successOf(context),
        ),
      );

      await _actualizar();
    } catch (error) {
      debugPrint('Error al editar perfil: $error');

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(
            'No fue posible actualizar los datos personales.',
          ),
          backgroundColor: AppColors.errorOf(context),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _cuentaEnProceso = null);
      }
    }
  }

  Future<void> _eliminarUsuario(_Persona persona) async {
    if (_cuentaEnProceso != null ||
        persona.id.isEmpty ||
        _esCuentaActual(persona) ||
        !['Cliente', 'Personal'].contains(persona.tipoAcceso)) {
      return;
    }

    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          icon: Icon(
            Icons.person_remove_outlined,
            color: AppColors.errorOf(ctx),
            size: 40,
          ),
          title: const Text('Eliminar usuario'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '¿Estás seguro de que deseas eliminar esta cuenta?',
              ),
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.errorOf(ctx).withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      persona.nombreCompleto,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(persona.correo),
                    const SizedBox(height: 4),
                    Text(persona.etiquetaRol),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.warning_amber_rounded,
                    color: AppColors.errorOf(ctx),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Esta acción es permanente y no se puede '
                      'deshacer. Las cuentas con historial de '
                      'pedidos no podrán eliminarse.',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancelar'),
            ),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.errorOf(ctx),
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.of(ctx).pop(true),
              icon: const Icon(Icons.delete_outline),
              label: const Text('Eliminar'),
            ),
          ],
        );
      },
    );

    if (!mounted || confirmar != true || _cuentaEnProceso != null) {
      return;
    }

    setState(() => _cuentaEnProceso = persona.id);

    bool exito = false;
    String mensaje = 'No fue posible eliminar la cuenta.';

    try {
      final cliente = Supabase.instance.client;
      final sesion = cliente.auth.currentSession;

      if (sesion == null) {
        throw StateError('No hay una sesión activa.');
      }

      final respuesta = await cliente.functions.invoke(
        'admin-eliminar-usuario',
        headers: {
          'Authorization': 'Bearer ${sesion.accessToken}',
        },
        body: {
          'usuario_id': persona.id,
        },
      );

      final resultado = respuesta.data;

      if (respuesta.status == 200 &&
          resultado is Map &&
          resultado['success'] == true) {
        exito = true;
        mensaje = 'Usuario eliminado correctamente.';
      }
    } on FunctionException catch (error) {
      final detalle = error.details;
      final codigo = detalle is Map ? detalle['codigo'] : null;

      if (codigo == 'tiene_pedidos') {
        mensaje = 'No puedes eliminar una cuenta '
            'con historial de pedidos.';
      } else if (codigo == 'tiene_archivos') {
        mensaje = 'La cuenta tiene archivos asociados '
            'que deben revisarse.';
      } else if (codigo == 'cuenta_protegida') {
        mensaje = 'Esta cuenta está protegida.';
      } else if (codigo == 'usuario_inexistente') {
        mensaje = 'El usuario ya no existe.';
      } else if (error.status == 401) {
        mensaje = 'Tu sesión ha expirado. '
            'Inicia sesión nuevamente.';
      } else if (error.status == 403) {
        mensaje = 'No tienes permisos para eliminar esta cuenta.';
      } else if (error.status == 409) {
        mensaje = 'No se puede eliminar la cuenta '
            'debido a sus dependencias.';
      } else if (error.status == 404) {
        mensaje = 'El servicio de eliminación no está disponible.';
      }
    } catch (_) {
      mensaje = 'No se pudo confirmar la eliminación. '
          'Revisa tu conexión y actualiza la lista.';
    } finally {
      if (mounted) {
        setState(() => _cuentaEnProceso = null);
      }
    }

    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(mensaje),
        backgroundColor:
            exito ? AppColors.successOf(context) : AppColors.errorOf(context),
      ),
    );

    await _actualizar();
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
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _cuentaEnProceso == null ? _crearUsuario : null,
        backgroundColor: Theme.of(context).colorScheme.primary,
        foregroundColor: Theme.of(context).colorScheme.onPrimary,
        shape: const StadiumBorder(),
        elevation: 3,
        icon: const Icon(Icons.person_add_alt_1, size: 20),
        label: const Text(
          'Crear usuario',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: TextField(
                onChanged: (valor) =>
                    setState(() => _busqueda = valor.trim().toLowerCase()),
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: 'Buscar personas',
                  prefixIcon: const Icon(Icons.search),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(28),
                    borderSide: BorderSide.none,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(28),
                    borderSide: BorderSide(
                      color: AppColors.dividerOf(context),
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(28),
                    borderSide: BorderSide(
                      color: AppColors.primaryOf(context),
                      width: 1.5,
                    ),
                  ),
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
                      padding: const EdgeInsets.fromLTRB(18, 8, 18, 100),
                      children: [
                        AdminResumen(
                          compacto: true,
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
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'Cuentas registradas',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            Text(
                              '${filtrados.length} de ${todos.length}',
                              style: TextStyle(
                                fontSize: 12,
                                color: AppColors.textSecondaryOf(context),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              for (final (index, etiqueta) in [
                                'Todos',
                                'Clientes',
                                'Empleados',
                                'Admin.',
                              ].indexed)
                                Padding(
                                  padding: const EdgeInsets.only(right: 8),
                                  child: ChoiceChip(
                                    label: Text(etiqueta),
                                    selected: _indicadorRol == index,
                                    showCheckmark: true,
                                    checkmarkColor:
                                        Theme.of(context).colorScheme.onPrimary,
                                    selectedColor:
                                        Theme.of(context).colorScheme.primary,
                                    backgroundColor:
                                        AppColors.surfaceOf(context),
                                    side: BorderSide(
                                      color: _indicadorRol == index
                                          ? Theme.of(context)
                                              .colorScheme
                                              .primary
                                          : AppColors.dividerOf(context),
                                    ),
                                    labelStyle: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: _indicadorRol == index
                                          ? Theme.of(context)
                                              .colorScheme
                                              .onPrimary
                                          : AppColors.textSecondaryOf(context),
                                    ),
                                    onSelected: (_) {
                                      setState(() => _indicadorRol = index);
                                    },
                                  ),
                                ),
                            ],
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
