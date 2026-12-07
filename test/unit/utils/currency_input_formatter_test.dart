import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cafeteria_escom/core/utils/currency_input_formatter.dart';

void main() {
  group('PesosMilesInputFormatter & FormatoMoneda Tests', () {
    const formatter = PesosMilesInputFormatter();

    TextEditingValue aplicar(String nuevo, {String anterior = ''}) {
      return formatter.formatEditUpdate(
        TextEditingValue(text: anterior),
        TextEditingValue(
          text: nuevo,
          selection: TextSelection.collapsed(offset: nuevo.length),
        ),
      );
    }

    test('separa con comas cada 3 cifras', () {
      expect(aplicar('200').text, '200');
      expect(aplicar('1000').text, '1,000');
      expect(aplicar('12500').text, '12,500');
      expect(aplicar('123456').text, '123,456');
    });

    test('permite hasta 2 decimales y rechaza caracteres no numericos', () {
      expect(aplicar('1250.5').text, '1,250.5');
      expect(aplicar('1250.50').text, '1,250.50');
      expect(aplicar('1250.501', anterior: '1,250.50').text, '1,250.50');
      expect(aplicar('12a', anterior: '12').text, '12');
    });

    test('FormatoMoneda formatea y parsea correctamente con comas', () {
      expect(FormatoMoneda.formatear(1250.5), '1,250.50');
      expect(FormatoMoneda.formatear(1000, conDecimales: false), '1,000');
      expect(FormatoMoneda.parsear('1,250.50'), 1250.5);
      expect(FormatoMoneda.parsear('\$200'), 200.0);
      expect(FormatoMoneda.parsear(''), isNull);
    });
  });
}
