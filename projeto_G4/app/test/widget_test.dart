// Testes das traduções de estado (não precisam de Supabase nem de rede).
import 'package:alarme_g4/estados.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('estado da central', () {
    expect(visualCentral('ALARME').texto, 'ALARME');
    expect(visualCentral(null).texto, 'Sem informação');
  });

  test('evento de zona violada', () {
    expect(textoEvento({'tipo': 'ZONA_VIOLADA', 'zona': 3, 'detalhe': '2 sensores'}),
        'Zona 3 violada (2 sensores)');
  });
}
