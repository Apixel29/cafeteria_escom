import 'package:flutter_test/flutter_test.dart';
import 'package:cafeteria_escom/core/utils/salon_validator.dart';

void main() {
  group('SalonValidator Tests', () {
    test('acepta salones validos de edificios 1000-4000, pisos 000-200 y salones 01-13', () {
      for (final valido in [
        '1001',
        '1013',
        '1105',
        '1213',
        '2001',
        '2105',
        '2210',
        '3009',
        '3112',
        '4001',
        '4108',
        '4213',
      ]) {
        expect(SalonValidator.esValido(valido), true, reason: 'Debio aceptar $valido');
        expect(SalonValidator.validar(valido), isNull);
        expect(SalonValidator.describir(valido), isNotNull);
      }
    });

    test('rechaza edificios fuera de 1000-4000', () {
      expect(SalonValidator.esValido('0101'), false);
      expect(SalonValidator.esValido('5101'), false);
      expect(SalonValidator.validar('5101'), contains('Edificio no válido'));
    });

    test('rechaza pisos fuera de 000, 100 y 200', () {
      expect(SalonValidator.esValido('1301'), false);
      expect(SalonValidator.esValido('2405'), false);
      expect(SalonValidator.validar('2301'), contains('Piso no válido'));
    });

    test('rechaza numeros de salon fuera de 01-13', () {
      expect(SalonValidator.esValido('1000'), false);
      expect(SalonValidator.esValido('2114'), false);
      expect(SalonValidator.esValido('3299'), false);
      expect(SalonValidator.validar('2114'), contains('del 01 al 13'));
    });

    test('rechaza formatos incompletos o no numericos', () {
      expect(SalonValidator.esValido(''), false);
      expect(SalonValidator.esValido('210'), false);
      expect(SalonValidator.esValido('21055'), false);
      expect(SalonValidator.esValido('21a5'), false);
      expect(SalonValidator.describir('9999'), isNull);
    });
  });
}
