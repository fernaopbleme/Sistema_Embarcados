// voz.dart — G4
// Grava a fala do morador (web e Android) e devolve um WAV para a função voz-comando.
// Grava PCM 16 bits, 16 kHz, mono, pelo fluxo do pacote record (funciona igual no
// navegador e no celular) e monta o cabeçalho WAV aqui.
import 'dart:async';
import 'dart:typed_data';

import 'package:record/record.dart';

class Gravador {
  static const taxa = 16000;
  static const limite = Duration(seconds: 8);   // fala curta: um comando por vez

  final _rec = AudioRecorder();
  final _pedacos = BytesBuilder(copy: false);
  StreamSubscription<Uint8List>? _sub;
  Timer? _limite;

  bool get gravando => _sub != null;

  /// Pede o microfone e começa a gravar. [aoEstourar] é chamado se passar de 8 s.
  Future<bool> comecar({void Function()? aoEstourar}) async {
    if (!await _rec.hasPermission()) return false;
    _pedacos.clear();
    final fluxo = await _rec.startStream(const RecordConfig(
      encoder: AudioEncoder.pcm16bits,
      sampleRate: taxa,
      numChannels: 1,
      noiseSuppress: true,
    ));
    _sub = fluxo.listen(_pedacos.add);
    _limite = Timer(limite, () => aoEstourar?.call());
    return true;
  }

  /// Para e devolve o áudio em WAV (vazio se não gravou nada).
  Future<Uint8List> parar() async {
    _limite?.cancel();
    await _rec.stop();
    await _sub?.cancel();
    _sub = null;
    return wav(_pedacos.takeBytes(), taxa);
  }

  Future<void> dispose() async {
    _limite?.cancel();
    await _sub?.cancel();
    await _rec.dispose();
  }
}

/// Cabeçalho WAV (RIFF) de 44 bytes + amostras PCM 16 bits mono.
Uint8List wav(Uint8List pcm, int taxa) {
  final cab = ByteData(44);
  void texto(int pos, String s) {
    for (var i = 0; i < s.length; i++) {
      cab.setUint8(pos + i, s.codeUnitAt(i));
    }
  }

  texto(0, 'RIFF');
  cab.setUint32(4, 36 + pcm.length, Endian.little);
  texto(8, 'WAVE');
  texto(12, 'fmt ');
  cab.setUint32(16, 16, Endian.little);          // tamanho do bloco fmt
  cab.setUint16(20, 1, Endian.little);           // PCM
  cab.setUint16(22, 1, Endian.little);           // mono
  cab.setUint32(24, taxa, Endian.little);
  cab.setUint32(28, taxa * 2, Endian.little);    // bytes por segundo
  cab.setUint16(32, 2, Endian.little);           // bytes por amostra
  cab.setUint16(34, 16, Endian.little);          // bits por amostra
  texto(36, 'data');
  cab.setUint32(40, pcm.length, Endian.little);
  return (BytesBuilder()
        ..add(cab.buffer.asUint8List())
        ..add(pcm))
      .toBytes();
}
