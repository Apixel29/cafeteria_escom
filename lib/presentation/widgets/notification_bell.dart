import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/constants/app_colors.dart';
import '../../core/services/notification_service.dart';

Stream<List<Map<String, dynamic>>> _notificaciones(String uid) =>
    Supabase.instance.client
        .from('notificaciones')
        .stream(primaryKey: ['id'])
        .eq('usuario_id', uid)
        .order('created_at', ascending: false);

class NotificationBell extends StatefulWidget {
  const NotificationBell({super.key});

  @override
  State<NotificationBell> createState() => _NotificationBellState();
}

class _NotificationBellState extends State<NotificationBell> {
  StreamSubscription<List<Map<String, dynamic>>>? _subscription;
  String? _uid;
  Set<String>? _knownIds;
  int _unread = 0;
  bool _error = false;

  @override
  void initState() {
    super.initState();
    _uid = Supabase.instance.client.auth.currentUser?.id;
    _listen();
  }

  void _listen() {
    final uid = _uid;
    if (uid == null) return;
    _subscription = _notificaciones(uid).listen((rows) {
      if (!mounted || Supabase.instance.client.auth.currentUser?.id != uid) {
        return;
      }
      final previous = _knownIds;
      final newRows = previous == null
          ? <Map<String, dynamic>>[]
          : rows
              .where((row) =>
                  !previous.contains(row['id'].toString()) &&
                  row['leida'] != true)
              .toList();
      _knownIds = rows.map((row) => row['id'].toString()).toSet();
      setState(() {
        _unread = rows.where((row) => row['leida'] != true).length;
        _error = false;
      });
      if (newRows.isNotEmpty) {
        for (final row in newRows.take(3)) {
          final titulo = (row['titulo'] ?? 'Nueva notificación').toString();
          final mensaje = (row['mensaje'] ?? '').toString();
          final tipo = (row['tipo'] ?? 'general').toString();
          final id = row['id']?.toString();
          unawaited(
            NotificationService.instance.mostrarNotificacionPedido(
              titulo: titulo,
              cuerpo: mensaje.isNotEmpty ? mensaje : titulo,
              notificacionId: id,
              tipo: tipo,
            ),
          );
        }
      }
    }, onError: (Object error, StackTrace stackTrace) {
      if (mounted) setState(() => _error = true);
    });
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  Future<void> _open() async {
    final uid = _uid;
    if (uid == null || Supabase.instance.client.auth.currentUser?.id != uid) {
      return;
    }
    await Navigator.of(context).push<void>(MaterialPageRoute<void>(
      builder: (_) => _NotificationsScreen(uid: uid),
    ));
    if (!mounted) return;
    await _subscription?.cancel();
    if (!mounted) return;
    _listen();
  }

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: _error ? 'Notificaciones (reintentar)' : 'Notificaciones',
      onPressed: _uid == null ? null : _open,
      icon: Badge(
        isLabelVisible: _unread > 0,
        label: Text(_unread > 99 ? '99+' : '$_unread'),
        child: const Icon(Icons.notifications_none_outlined),
      ),
    );
  }
}

class _NotificationsScreen extends StatefulWidget {
  const _NotificationsScreen({required this.uid});
  final String uid;

  @override
  State<_NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<_NotificationsScreen> {
  late Stream<List<Map<String, dynamic>>> _stream;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _stream = _notificaciones(widget.uid);
  }

  void _reload() {
    setState(() => _stream = _notificaciones(widget.uid));
  }

  Future<void> _markRead({String? id}) async {
    if (_saving ||
        Supabase.instance.client.auth.currentUser?.id != widget.uid) {
      return;
    }
    setState(() => _saving = true);
    try {
      final query = Supabase.instance.client
          .from('notificaciones')
          .update({'leida': true})
          .eq('usuario_id', widget.uid)
          .eq('leida', false);
      if (id == null) {
        await query;
      } else {
        await query.eq('id', id);
      }
      if (mounted) _reload();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('No pudimos marcar la notificación. Intenta de nuevo.'),
        ));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  IconData _icon(String type) => switch (type) {
        'recibido' || 'nuevo_pedido' => Icons.receipt_long_outlined,
        'preparando' => Icons.soup_kitchen_outlined,
        'listo' => Icons.shopping_bag_outlined,
        'llegada_salon' => Icons.notifications_active_outlined,
        'entregado' || 'completado' => Icons.check_circle_outline,
        'pedido_ampliado' || 'ampliacion_cliente' => Icons.add_shopping_cart,
        'cancelado' || 'cancelacion_cliente' => Icons.cancel_outlined,
        'agotado' => Icons.warning_amber_rounded,
        'disponible' => Icons.inventory_2_outlined,
        _ => Icons.notifications_none_outlined,
      };

  String _date(dynamic value) {
    final date = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
    return date == null ? '' : DateFormat('dd/MM/yyyy HH:mm').format(date);
  }

  @override
  Widget build(BuildContext context) {
    final primary = AppColors.primaryOf(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notificaciones'),
        actions: [
          IconButton(
            tooltip: 'Actualizar',
            onPressed: _saving ? null : _reload,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: StreamBuilder<List<Map<String, dynamic>>>(
          stream: _stream,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Center(
                  child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.cloud_off_outlined, size: 48),
                  const SizedBox(height: 12),
                  const Text('No pudimos consultar tus notificaciones.'),
                  TextButton(
                      onPressed: _reload, child: const Text('Reintentar')),
                ],
              ));
            }
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final rows = snapshot.data!;
            final unread = rows.where((row) => row['leida'] != true).length;
            if (rows.isEmpty) {
              return Center(
                  child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.notifications_none_outlined,
                      size: 64, color: primary),
                  const SizedBox(height: 16),
                  const Text('Todavía no tienes notificaciones'),
                  const Text('Aquí aparecerán las novedades de tus pedidos.'),
                ],
              ));
            }
            return Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                child: Row(children: [
                  Expanded(
                      child: Text('$unread sin leer',
                          style: Theme.of(context).textTheme.titleSmall)),
                  TextButton(
                    onPressed:
                        unread == 0 || _saving ? null : () => _markRead(),
                    child: const Text('Marcar todas como leídas'),
                  ),
                ]),
              ),
              if (_saving) const LinearProgressIndicator(),
              Expanded(
                  child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 20),
                itemCount: rows.length,
                separatorBuilder: (context, index) => const SizedBox(height: 6),
                itemBuilder: (context, index) {
                  final row = rows[index];
                  final read = row['leida'] == true;
                  return Card(
                    elevation: 0,
                    color: read ? null : primary.withValues(alpha: 0.09),
                    child: ListTile(
                      onTap: read || _saving
                          ? null
                          : () => _markRead(id: row['id'].toString()),
                      leading: CircleAvatar(
                        backgroundColor: primary.withValues(alpha: 0.13),
                        foregroundColor: primary,
                        child: Icon(_icon(row['tipo'].toString())),
                      ),
                      title: Text((row['titulo'] ?? '').toString(),
                          style: TextStyle(
                              fontWeight:
                                  read ? FontWeight.w500 : FontWeight.bold)),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text((row['mensaje'] ?? '').toString()),
                          const SizedBox(height: 5),
                          Text(_date(row['created_at']),
                              style: Theme.of(context).textTheme.bodySmall),
                        ],
                      ),
                      trailing: read
                          ? null
                          : Icon(Icons.circle, size: 10, color: primary),
                    ),
                  );
                },
              )),
            ]);
          },
        ),
      ),
    );
  }
}
