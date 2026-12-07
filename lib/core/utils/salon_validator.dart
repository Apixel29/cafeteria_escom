/// Validador de salones existentes de ESCOM-IPN.
///
/// Reglas:
/// - Edificios: 1000, 2000, 3000 y 4000 (primer dígito 1..4)
/// - Pisos: 000, 100 y 200 (segundo dígito 0..2)
/// - Salones: 01 al 13 (últimos dos dígitos 01..13)
class SalonValidator {
  SalonValidator._();

  static final RegExp _patronSalonValido = RegExp(r'^[1-4][0-2](0[1-9]|1[0-3])$');

  /// Normaliza espacios externos del código de salón.
  static String normalizar(String valor) => valor.trim();

  /// Retorna `true` si el salón cumple estrictamente las reglas de ESCOM.
  static bool esValido(String valor) =>
      _patronSalonValido.hasMatch(normalizar(valor));

  /// Retorna un mensaje de error explicativo o `null` si es válido.
  static String? validar(String? valor) {
    final limpio = normalizar(valor ?? '');
    if (limpio.isEmpty) {
      return 'Ingresa el número de salón (4 dígitos, ej. 2105).';
    }
    if (!RegExp(r'^\d+$').hasMatch(limpio)) {
      return 'Ingresa únicamente los 4 dígitos del salón (ej. 2105).';
    }
    if (limpio.length != 4) {
      return 'El salón debe tener exactamente 4 dígitos (ej. 1001 a 4213).';
    }

    final edificio = int.parse(limpio[0]);
    final piso = int.parse(limpio[1]);
    final numeroSalon = int.parse(limpio.substring(2));

    if (edificio < 1 || edificio > 4) {
      return 'Edificio no válido. Solo existen los edificios 1000, 2000, 3000 y 4000.';
    }
    if (piso < 0 || piso > 2) {
      return 'Piso no válido. Solo existen los pisos 000, 100 y 200.';
    }
    if (numeroSalon < 1 || numeroSalon > 13) {
      return 'Salón no válido. En cada piso los salones van del 01 al 13.';
    }
    return null;
  }

  /// Describe de forma legible el edificio, piso y salón si el código es válido.
  static String? describir(String valor) {
    final limpio = normalizar(valor);
    if (!esValido(limpio)) return null;
    final edificio = '${limpio[0]}000';
    final piso = switch (limpio[1]) {
      '0' => 'Planta baja (000)',
      '1' => 'Piso 100',
      '2' => 'Piso 200',
      _ => '',
    };
    final numero = limpio.substring(2);
    return 'Edificio $edificio · $piso · Salón $numero';
  }
}
