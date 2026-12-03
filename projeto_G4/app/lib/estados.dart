// estados.dart — G4
// Tradução dos códigos que vêm da central (docs/topicos_mqtt.md) para texto, cor e ícone.
import 'package:flutter/material.dart';

class Visual {
  final String texto;
  final Color cor;
  final IconData icone;
  const Visual(this.texto, this.cor, this.icone);
}

Visual visualCentral(String? estado) => switch (estado) {
      'DESARMADO' => const Visual('Desarmada', Colors.blueGrey, Icons.lock_open),
      'TEMPO_SAIDA' => const Visual('Armando (tempo de saída)', Colors.amber, Icons.timer),
      'ARMADO' => const Visual('Armada', Colors.green, Icons.lock),
      'ATRASO' => const Visual('Atraso de entrada', Colors.orange, Icons.hourglass_top),
      'ALARME' => const Visual('ALARME', Colors.red, Icons.campaign),
      _ => const Visual('Sem informação', Colors.grey, Icons.help_outline),
    };

Visual visualZona(String? estado) => switch (estado) {
      'ISOLADA' => const Visual('Isolada', Colors.grey, Icons.block),
      'MONITORA' => const Visual('Monitorando', Colors.blueGrey, Icons.visibility),
      'VIGIA' => const Visual('Vigiando', Colors.green, Icons.shield),
      'CONFIRMA' => const Visual('Confirmando', Colors.orange, Icons.warning_amber),
      'AL_NORMAL' => const Visual('VIOLADA', Colors.red, Icons.warning),
      'AL_DEG' => const Visual('VIOLADA (degradado)', Colors.deepOrange, Icons.warning),
      _ => const Visual('Sem informação', Colors.grey, Icons.help_outline),
    };

/// Cômodo e sensores de cada zona (README do projeto).
const comodos = {
  1: ('noroeste', 'PIR + vibração'),
  2: ('nordeste', 'microfone + reed'),
  3: ('sudoeste', 'toque + barreira'),
  4: ('sudeste', 'força + ultrassom'),
};

String textoEvento(Map<String, dynamic> e) {
  final z = e['zona'];
  final d = (e['detalhe'] as String?) ?? '';
  return switch (e['tipo']) {
    'ZONA_VIOLADA' => 'Zona $z violada${d.isEmpty ? '' : ' ($d)'}',
    'ALARME' => 'Alarme disparado${d.isEmpty ? '' : ' — $d'}',
    'ARMADO' => 'Central armada',
    'DESARMADO' => 'Central desarmada',
    'SENSOR' => 'Sensor da zona $z acionado (central desarmada)',
    'FALHA' => 'Falha na zona $z${d.isEmpty ? '' : ' ($d)'}',
    'FALHA_RESOLVIDA' => 'Falha da zona $z resolvida',
    'RECONHECIDO' => 'Falhas reconhecidas',
    'ZONA_ISOLADA' => 'Zona $z isolada',
    'ZONA_ATIVA' => 'Zona $z reativada',
    'ESP_REINICIADA' => 'ESP32 reiniciada pelo FPGA',
    final outro => '$outro',
  };
}

String textoOrigem(String? origem) {
  if (origem == null || origem == 'central') return '';
  if (origem.startsWith('app')) return 'pelo app';
  if (origem.startsWith('voz')) return 'por voz';
  if (origem == 'ia') return 'pela IA';
  return 'na central';
}

/// Texto de um comando, para confirmar e para os avisos ("Isolar a zona 1 (noroeste)").
String descreverComando(String cmd, int? zona) {
  final onde = zona == null ? '' : ' a zona $zona (${comodos[zona]?.$1 ?? '?'})';
  return switch (cmd) {
    'ARMAR' => 'Armar a central',
    'DESARMAR' => 'Desarmar a central',
    'RECONHECER' => 'Reconhecer as falhas',
    'ISOLAR' => 'Isolar$onde',
    'REATIVAR' => 'Reativar$onde',
    'DISPARAR' => 'Disparar o alarme agora (pânico)',
    _ => cmd,
  };
}

/// "14:05:09 · 01/12" no fuso do aparelho.
String dataHora(Object? iso) {
  if (iso is! String) return '-';
  final t = DateTime.tryParse(iso)?.toLocal();
  if (t == null) return '-';
  String d2(int n) => n.toString().padLeft(2, '0');
  return '${d2(t.hour)}:${d2(t.minute)}:${d2(t.second)} · ${d2(t.day)}/${d2(t.month)}';
}
