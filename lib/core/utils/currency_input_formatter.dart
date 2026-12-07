import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

/// Datos bancarios editables para pagos por transferencia en CafeterIA ESCOM.
class DatosTransferenciaCafeteria {
  DatosTransferenciaCafeteria._();

  static const String destinatario = 'Cafetería ESCOM IPN';
  static const String banco = 'BBVA México';
  static const String numeroCuenta = '0121 8001 5432 1098 76';
  static const String numeroCuentaSinEspacios = '012180015432109876';
}

/// Formatea montos en pesos mexicanos con separador de miles cada 3 cifras.
class FormatoMoneda {
  FormatoMoneda._();

  static final NumberFormat _formatoDecimal = NumberFormat('#,##0.00', 'en_US');
  static final NumberFormat _formatoEntero = NumberFormat('#,##0', 'en_US');

  /// Formatea un número como `1,250.00` (o sin decimales si `conDecimales == false`).
  static String formatear(double monto, {bool conDecimales = true}) {
    return conDecimales
        ? _formatoDecimal.format(monto)
        : _formatoEntero.format(monto);
  }

  /// Convierte un texto con comas (ej. `1,250.50`) a `double?`.
  static double? parsear(String texto) {
    final limpio = texto.replaceAll(',', '').replaceAll('\$', '').trim();
    if (limpio.isEmpty) return null;
    return double.tryParse(limpio);
  }

  /// Nombre legible del método de pago almacenado en Supabase.
  static String etiquetaMetodoPago(String? metodo) {
    return switch ((metodo ?? '').toLowerCase()) {
      'tarjeta' => 'Tarjeta',
      'transferencia' => 'Transferencia',
      _ => 'Efectivo',
    };
  }
}

/// InputFormatter para cantidades en pesos: permite dígitos y hasta 2 decimales,
/// insertando comas (`,`) cada 3 cifras en la parte entera.
class PesosMilesInputFormatter extends TextInputFormatter {
  final int maxEnteros;

  const PesosMilesInputFormatter({this.maxEnteros = 6});

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final textoCrudo = newValue.text.replaceAll(',', '');
    if (textoCrudo.isEmpty) {
      return const TextEditingValue(
        text: '',
        selection: TextSelection.collapsed(offset: 0),
      );
    }

    // Permitir solo dígitos y opcionalmente un punto con hasta 2 decimales.
    if (!RegExp(r'^\d*\.?\d{0,2}$').hasMatch(textoCrudo)) {
      return oldValue;
    }

    final partes = textoCrudo.split('.');
    var parteEntera = partes[0];
    if (parteEntera.length > maxEnteros) {
      return oldValue;
    }

    // Evitar múltiples ceros iniciales (ej. 005 -> 5), manteniendo "0" si es "0."
    if (parteEntera.length > 1) {
      parteEntera = parteEntera.replaceFirst(RegExp(r'^0+'), '');
      if (parteEntera.isEmpty) parteEntera = '0';
    }

    final enteraFormateada = parteEntera.isEmpty
        ? ''
        : _insertarComas(parteEntera);
    final resultado = partes.length > 1
        ? '$enteraFormateada.${partes[1]}'
        : enteraFormateada;

    return TextEditingValue(
      text: resultado,
      selection: TextSelection.collapsed(offset: resultado.length),
    );
  }

  static String _insertarComas(String digitos) {
    final buffer = StringBuffer();
    final len = digitos.length;
    for (var i = 0; i < len; i++) {
      if (i > 0 && (len - i) % 3 == 0) {
        buffer.write(',');
      }
      buffer.write(digitos[i]);
    }
    return buffer.toString();
  }
}
