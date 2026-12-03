// Testes das traduções de estado (não precisam de Supabase nem de rede).
import 'dart:typed_data';

import 'package:alarme_g4/estados.dart';
import 'package:alarme_g4/voz.dart';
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

  test('comandos novos descritos para confirmar', () {
    expect(descreverComando('ISOLAR', 1), 'Isolar a zona 1 (noroeste)');
    expect(descreverComando('REATIVAR', 4), 'Reativar a zona 4 (sudeste)');
    expect(descreverComando('DISPARAR', null), contains('pânico'));
  });

  test('origem do evento', () {
    expect(textoOrigem('voz:123'), 'por voz');
    expect(textoOrigem('ia'), 'pela IA');
    expect(textoOrigem('app:123'), 'pelo app');
  });

  test('cabeçalho WAV de 16 kHz mono', () {
    final w = wav(Uint8List(32000), 16000);   // 1 s de silêncio
    final d = ByteData.sublistView(w);
    expect(String.fromCharCodes(w.sublist(0, 4)), 'RIFF');
    expect(String.fromCharCodes(w.sublist(8, 12)), 'WAVE');
    expect(d.getUint32(24, Endian.little), 16000);
    expect(d.getUint16(34, Endian.little), 16);
    expect(d.getUint32(40, Endian.little), 32000);
    expect(w.length, 44 + 32000);
  });
}
