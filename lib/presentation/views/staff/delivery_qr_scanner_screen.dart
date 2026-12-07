import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/constants/app_colors.dart';

/// El personal escanea un código de entrega.
/// La confirmación real y los permisos se validan en Supabase.
class DeliveryQrScannerScreen extends StatefulWidget {
  const DeliveryQrScannerScreen({super.key});

  @override
  State<DeliveryQrScannerScreen> createState() => _DeliveryQrScannerScreenState();
}

class _DeliveryQrScannerScreenState extends State<DeliveryQrScannerScreen> {
  final MobileScannerController _controller = MobileScannerController();
  bool _procesando = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _escanear(String? valor) async {
    if (_procesando || valor == null) return;
    const prefijo = 'cafeteriaescom-entrega:';
    if (!valor.startsWith(prefijo)) return;
    final codigo = valor.substring(prefijo.length);
    final patronUuid = RegExp(
      r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
    );
    if (!patronUuid.hasMatch(codigo)) return;

    setState(() {
      _procesando = true;
      _error = null;
    });
    try {
      await _controller.stop();
      await Supabase.instance.client.rpc(
        'personal_confirmar_entrega',
        params: {'p_codigo': codigo},
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on PostgrestException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } catch (e) {
      debugPrint('Error al confirmar QR: $e');
      if (!mounted) return;
      setState(() => _error = 'No se pudo confirmar el pedido.');
    }
  }

  Future<void> _reintentar() async {
    if (!mounted) return;
    setState(() {
      _procesando = false;
      _error = null;
    });
    try {
      await _controller.start();
    } catch (e) {
      if (mounted) setState(() => _error = 'No se pudo iniciar la cámara.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Escanear entrega')),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final menorLado = constraints.maxWidth < constraints.maxHeight
              ? constraints.maxWidth
              : constraints.maxHeight;
          final tamanoCuadro = (menorLado * 0.68).clamp(220.0, 280.0);
          final ventanaEscaneo = Rect.fromCenter(
            center: Offset(
              constraints.maxWidth / 2,
              constraints.maxHeight / 2,
            ),
            width: tamanoCuadro,
            height: tamanoCuadro,
          );

          return Stack(
            children: [
              MobileScanner(
                controller: _controller,
                scanWindow: ventanaEscaneo,
                onDetect: (captura) {
                  if (captura.barcodes.isEmpty) return;
                  _escanear(captura.barcodes.first.rawValue);
                },
              ),
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: _QrOverlayPainter(
                      scanWindow: ventanaEscaneo,
                      borderColor: Colors.white,
                      cornerColor: AppColors.accent,
                    ),
                  ),
                ),
              ),
              Align(
                alignment: Alignment.topCenter,
                child: Container(
                  margin: const EdgeInsets.all(20),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.72),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Text(
                    'Coloca el código QR dentro del recuadro para confirmar la entrega.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white),
                  ),
                ),
              ),
              if (_procesando)
                Align(
                  alignment: Alignment.bottomCenter,
                  child: Container(
                    margin: const EdgeInsets.all(20),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surface,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_error == null) ...[
                          const CircularProgressIndicator(),
                          const SizedBox(height: 12),
                          const Text('Confirmando entrega...'),
                        ] else ...[
                          Text(
                            _error!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: AppColors.error),
                          ),
                          const SizedBox(height: 8),
                          ElevatedButton(
                            onPressed: _reintentar,
                            child: const Text('Volver a escanear'),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _QrOverlayPainter extends CustomPainter {
  final Rect scanWindow;
  final Color borderColor;
  final Color cornerColor;

  const _QrOverlayPainter({
    required this.scanWindow,
    required this.borderColor,
    required this.cornerColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const radio = Radius.circular(18);
    final recuadro = RRect.fromRectAndRadius(scanWindow, radio);

    // Fondo exterior con 50% de opacidad y centro totalmente transparente.
    final rutaFondo = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addRRect(recuadro);
    final pincelFondo = Paint()
      ..color = Colors.black.withValues(alpha: 0.50)
      ..style = PaintingStyle.fill;
    canvas.drawPath(rutaFondo, pincelFondo);

    // Borde sutil del recuadro central.
    final pincelBorde = Paint()
      ..color = borderColor.withValues(alpha: 0.75)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawRRect(recuadro, pincelBorde);

    // Esquinas resaltadas para facilitar el encuadre del QR.
    final pincelEsquinas = Paint()
      ..color = cornerColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.5
      ..strokeCap = StrokeCap.round;

    const largo = 26.0;
    const r = 18.0;
    final l = scanWindow.left;
    final t = scanWindow.top;
    final ri = scanWindow.right;
    final b = scanWindow.bottom;

    // Esquina superior izquierda
    canvas.drawPath(
      Path()
        ..moveTo(l, t + largo)
        ..lineTo(l, t + r)
        ..arcToPoint(Offset(l + r, t), radius: radio)
        ..lineTo(l + largo, t),
      pincelEsquinas,
    );
    // Esquina superior derecha
    canvas.drawPath(
      Path()
        ..moveTo(ri - largo, t)
        ..lineTo(ri - r, t)
        ..arcToPoint(Offset(ri, t + r), radius: radio)
        ..lineTo(ri, t + largo),
      pincelEsquinas,
    );
    // Esquina inferior izquierda
    canvas.drawPath(
      Path()
        ..moveTo(l, b - largo)
        ..lineTo(l, b - r)
        ..arcToPoint(Offset(l + r, b), radius: radio, clockwise: false)
        ..lineTo(l + largo, b),
      pincelEsquinas,
    );
    // Esquina inferior derecha
    canvas.drawPath(
      Path()
        ..moveTo(ri - largo, b)
        ..lineTo(ri - r, b)
        ..arcToPoint(Offset(ri, b - r), radius: radio, clockwise: false)
        ..lineTo(ri, b - largo),
      pincelEsquinas,
    );
  }

  @override
  bool shouldRepaint(covariant _QrOverlayPainter oldDelegate) {
    return oldDelegate.scanWindow != scanWindow ||
        oldDelegate.borderColor != borderColor ||
        oldDelegate.cornerColor != cornerColor;
  }
}
