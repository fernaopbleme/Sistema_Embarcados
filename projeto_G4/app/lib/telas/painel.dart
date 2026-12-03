// painel.dart — G4
// Estado da central e das 4 zonas em tempo real (tabela estado_atual), botões de comando,
// comando por voz e a chave da IA de risco.
// Um comando vira uma linha em "comandos"; o backend leva até a central e grava a resposta.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../estados.dart';
import '../voz.dart';

class TelaPainel extends StatefulWidget {
  const TelaPainel({super.key});

  @override
  State<TelaPainel> createState() => _TelaPainelState();
}

class _TelaPainelState extends State<TelaPainel> {
  final _db = Supabase.instance.client;
  late final Stream<List<Map<String, dynamic>>> _estado =
      _db.from('estado_atual').stream(primaryKey: ['chave']);
  late final Stream<List<Map<String, dynamic>>> _ia = _db.from('ia_config').stream(primaryKey: ['id']);
  final _gravador = Gravador();
  bool _enviando = false;
  bool _ouvindo = false;     // gravando
  bool _segurando = false;   // dedo (ou mouse) no botão
  bool _cancelar = false;    // arrastou para longe: soltar cancela
  bool _pensando = false;    // esperando a IA
  Offset _ondeApertou = Offset.zero;

  @override
  void dispose() {
    _gravador.dispose();
    super.dispose();
  }

  Future<void> _comando(String cmd, {int? zona, String origem = 'app', String? detalhe}) async {
    final aviso = ScaffoldMessenger.of(context);
    final nome = descreverComando(cmd, zona);
    setState(() => _enviando = true);
    try {
      final linha = await _db
          .from('comandos')
          .insert({
            'cmd': cmd,
            'origem': origem,
            if (zona != null) 'zona': zona,
            if (detalhe != null) 'detalhe': detalhe,
          })
          .select('id')
          .single();
      final id = linha['id'] as String;
      // Espera a resposta da central aparecer na própria linha do comando.
      final resposta = await _db
          .from('comandos')
          .stream(primaryKey: ['id'])
          .eq('id', id)
          .map<Map<String, dynamic>?>((l) => l.isEmpty ? null : l.first)
          .firstWhere((c) => c != null && c['respondido_em'] != null)
          .timeout(const Duration(seconds: 15));
      final ok = resposta!['ok'] == true;
      aviso.showSnackBar(SnackBar(
        backgroundColor: ok ? Colors.green : Colors.red,
        content: Text(ok ? '$nome: aceito' : '$nome: recusado (${resposta['motivo'] ?? ''})'),
      ));
    } on TimeoutException {
      aviso.showSnackBar(const SnackBar(
          content: Text('Sem resposta da central. O backend ou a ESP32 estão no ar?')));
    } catch (e) {
      aviso.showSnackBar(SnackBar(content: Text('Erro ao enviar: $e')));
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  // ------------------------------------------------------------------ voz
  // Como áudio de WhatsApp: segure para falar, solte para enviar, arraste para longe para cancelar.
  Future<void> _apertou(PointerDownEvent e) async {
    if (_enviando || _pensando || _ouvindo) return;
    final aviso = ScaffoldMessenger.of(context);
    HapticFeedback.mediumImpact();
    _segurando = true;
    _cancelar = false;
    _ondeApertou = e.position;
    final ok = await _gravador.comecar(aoEstourar: _soltou);   // 8 s: envia sozinho
    if (!ok) {
      _segurando = false;
      aviso.showSnackBar(const SnackBar(content: Text('Permita o microfone e segure o botão de novo.')));
      return;
    }
    if (!_segurando) {                               // soltou antes de começar (ex.: pedido de permissão)
      await _gravador.parar();
      aviso.showSnackBar(const SnackBar(content: Text('Segure o botão enquanto fala.')));
      return;
    }
    setState(() => _ouvindo = true);
  }

  void _moveu(PointerMoveEvent e) {
    final longe = (e.position - _ondeApertou).distance > 90;
    if (_ouvindo && longe != _cancelar) setState(() => _cancelar = longe);
  }

  Future<void> _soltou([PointerEvent? _]) async {
    _segurando = false;
    if (!_ouvindo) return;
    final aviso = ScaffoldMessenger.of(context);
    final audio = await _gravador.parar();
    final cancelou = _cancelar;
    setState(() {
      _ouvindo = false;
      _cancelar = false;
    });
    if (cancelou) {
      aviso.showSnackBar(const SnackBar(content: Text('Comando cancelado.')));
      return;
    }
    if (audio.length < 19200) {                      // menos de 0,6 s de fala
      aviso.showSnackBar(const SnackBar(content: Text('Segure o botão enquanto fala e solte no fim.')));
      return;
    }
    HapticFeedback.lightImpact();
    await _interpretar({'audio_base64': base64Encode(audio), 'mime': 'audio/wav'});
  }

  Future<void> _digitar() async {
    final campo = TextEditingController();
    final texto = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Comando por texto'),
        content: TextField(
          controller: campo,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'ex.: desligar a zona 1'),
          onSubmitted: (t) => Navigator.pop(c, t),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(c, campo.text), child: const Text('Enviar')),
        ],
      ),
    );
    if (texto != null && texto.trim().isNotEmpty) await _interpretar({'texto': texto.trim()});
  }

  /// Confiança mínima para executar a fala direto, sem perguntar.
  static const _confiancaDireta = 0.75;

  /// Manda a fala (ou o texto) para a IA e executa o comando que ela entendeu.
  Future<void> _interpretar(Map<String, dynamic> corpo) async {
    final aviso = ScaffoldMessenger.of(context);
    setState(() => _pensando = true);
    Map<String, dynamic> r;
    try {
      final resp = await _db.functions.invoke('voz-comando', body: corpo);
      r = Map<String, dynamic>.from(resp.data as Map);
    } on FunctionException catch (e) {
      aviso.showSnackBar(SnackBar(content: Text('A IA não respondeu: ${e.details ?? e.status}')));
      return;
    } catch (e) {
      aviso.showSnackBar(SnackBar(content: Text('Erro na IA: $e')));
      return;
    } finally {
      if (mounted) setState(() => _pensando = false);
    }
    if (!mounted) return;
    final acao = r['acao'] as String? ?? 'NENHUMA';
    final zona = r['zona'] as int?;
    final ouvido = r['transcricao'] as String? ?? '';
    if (acao == 'NENHUMA') {
      aviso.showSnackBar(SnackBar(
          content: Text('Ouvi "$ouvido", mas não é um comando. ${r['motivo'] ?? ''}'.trim())));
      return;
    }
    // Como um áudio de WhatsApp: soltou o botão, o comando vai. Numa emergência não dá tempo de
    // confirmar (pânico, ou desarmar um alarme falso). Só pergunta quando a IA não tem certeza.
    final confianca = (r['confianca'] as num? ?? 0).toDouble();
    if (confianca >= _confiancaDireta) {
      aviso.showSnackBar(SnackBar(
        backgroundColor: acao == 'DISPARAR' ? Colors.red : null,
        duration: const Duration(seconds: 3),
        content: Text('Ouvi "$ouvido" → ${descreverComando(acao, zona)}'),
      ));
      await _comando(acao, zona: zona, origem: 'voz', detalhe: ouvido);
      return;
    }
    final confirmou = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        icon: const Icon(Icons.record_voice_over),
        title: Text(descreverComando(acao, zona)),
        content: Text('Ouvi: "$ouvido"\nNão tenho certeza (${(confianca * 100).round()}%). Executo?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Executar')),
        ],
      ),
    );
    if (confirmou == true) await _comando(acao, zona: zona, origem: 'voz', detalhe: ouvido);
  }

  // ------------------------------------------------------------------ tela
  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _estado,
      builder: (context, snap) {
        if (snap.hasError) return Center(child: Text('Erro: ${snap.error}'));
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());

        final porChave = {
          for (final l in snap.data!) l['chave'] as String: l['dados'] as Map<String, dynamic>
        };
        final central = porChave['central'];
        final estado = central?['estado'] as String?;
        final online = porChave['esp']?['status'] == 'online';
        final v = visualCentral(estado);
        final texto = Theme.of(context).textTheme;
        final ocupado = _enviando || _pensando;

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (!online)
              Card(
                color: Colors.orange.shade100,
                child: const ListTile(
                  leading: Icon(Icons.wifi_off),
                  title: Text('Central sem conexão com a internet'),
                  subtitle: Text('Os dados abaixo podem estar desatualizados.'),
                ),
              ),
            Card(
              color: v.cor.withValues(alpha: 0.15),
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                leading: Icon(v.icone, color: v.cor, size: 40),
                title: Text(v.texto, style: texto.titleLarge),
                subtitle: Text('Atraso: ${central?['atraso_s'] ?? '-'} s · ${dataHora(central?['ts'])}'),
              ),
            ),
            const SizedBox(height: 12),
            _BotaoVoz(
              ouvindo: _ouvindo,
              cancelar: _cancelar,
              pensando: _pensando,
              bloqueado: _enviando,
              aoApertar: _apertou,
              aoMover: _moveu,
              aoSoltar: _soltou,
            ),
            Align(
              child: TextButton.icon(
                onPressed: ocupado || _ouvindo ? null : _digitar,
                icon: const Icon(Icons.keyboard, size: 18),
                label: const Text('ou digite um comando'),
              ),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: ocupado || estado != 'DESARMADO' ? null : () => _comando('ARMAR'),
                  icon: const Icon(Icons.lock),
                  label: const Text('Armar'),
                ),
                FilledButton.tonalIcon(
                  // Desarmar fica sempre disponível, exceto quando já está desarmada.
                  onPressed: ocupado || estado == 'DESARMADO' ? null : () => _comando('DESARMAR'),
                  icon: const Icon(Icons.lock_open),
                  label: const Text('Desarmar'),
                ),
                OutlinedButton.icon(
                  onPressed: ocupado || estado != 'DESARMADO' ? null : () => _comando('RECONHECER'),
                  icon: const Icon(Icons.task_alt),
                  label: const Text('Reconhecer falhas'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const SizedBox(height: 16),
            Text('Zonas', style: texto.titleMedium),
            for (var n = 1; n <= 4; n++)
              _CartaoZona(
                n: n,
                dados: porChave['zona/$n'],
                ocupado: ocupado,
                aoIsolar: (isolar) => _comando(isolar ? 'ISOLAR' : 'REATIVAR', zona: n),
              ),
            const SizedBox(height: 16),
            Text('Inteligência artificial', style: texto.titleMedium),
            _CartaoIa(stream: _ia),
          ],
        );
      },
    );
  }
}

/// Botão grande de voz: segure para falar, solte para enviar (como um áudio de WhatsApp).
class _BotaoVoz extends StatelessWidget {
  final bool ouvindo, cancelar, pensando, bloqueado;
  final void Function(PointerDownEvent) aoApertar;
  final void Function(PointerMoveEvent) aoMover;
  final void Function(PointerEvent) aoSoltar;
  const _BotaoVoz({
    required this.ouvindo,
    required this.cancelar,
    required this.pensando,
    required this.bloqueado,
    required this.aoApertar,
    required this.aoMover,
    required this.aoSoltar,
  });

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    final desligado = pensando || bloqueado;
    final cor = cancelar
        ? Colors.grey.shade600
        : ouvindo
            ? Colors.red
            : desligado
                ? cores.secondary
                : cores.primary;
    final (icone, titulo, dica) = cancelar
        ? (Icons.close, 'Solte para cancelar', 'volte o dedo para o botão para enviar')
        : ouvindo
            ? (Icons.mic, 'Ouvindo...', 'solte para enviar · arraste para longe para cancelar')
            : pensando
                ? (Icons.hourglass_top, 'Entendendo...', 'a IA está interpretando a sua fala')
                : (Icons.mic_none, 'Segure para falar', 'ex.: "desligar a zona 1" ou "socorro"');
    return Semantics(
      button: true,
      label: 'Comando de voz. $titulo',
      // segura o arrasto vertical para a lista não rolar enquanto o dedo está no botão
      child: GestureDetector(
        onVerticalDragStart: (_) {},
        onVerticalDragUpdate: (_) {},
        onVerticalDragEnd: (_) {},
        child: Listener(
          onPointerDown: desligado ? null : aoApertar,
          onPointerMove: aoMover,
          onPointerUp: aoSoltar,
          onPointerCancel: aoSoltar,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            height: ouvindo ? 150 : 130,
            decoration: BoxDecoration(
              color: cor,
              borderRadius: BorderRadius.circular(28),
              boxShadow: ouvindo ? [BoxShadow(color: Colors.red.withValues(alpha: 0.4), blurRadius: 24)] : null,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                pensando
                    ? const SizedBox(width: 48, height: 48, child: CircularProgressIndicator(strokeWidth: 4))
                    : Icon(icone, size: 64, color: Colors.white),
                const SizedBox(width: 16),
                Flexible(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(titulo,
                          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                              color: Colors.white, fontWeight: FontWeight.bold)),
                      Text(dica, style: const TextStyle(color: Colors.white70)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CartaoZona extends StatelessWidget {
  final int n;
  final Map<String, dynamic>? dados;
  final bool ocupado;
  final void Function(bool isolar) aoIsolar;
  const _CartaoZona({required this.n, required this.dados, required this.ocupado, required this.aoIsolar});

  @override
  Widget build(BuildContext context) {
    final estado = dados?['estado'] as String?;
    final v = visualZona(estado);
    final falha = dados?['falha'] == true;
    final pronta = dados?['pronta'] != false;
    final isolada = estado == 'ISOLADA';
    final (comodo, sensores) = comodos[n]!;
    final extras = [
      if (falha) 'FALHA no cabo ou sensor',
      if (!pronta && !falha) 'não pronta',
    ];
    return Card(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: v.cor,
          foregroundColor: Colors.white,
          child: Text('$n'),
        ),
        title: Text('Zona $n · $comodo'),
        subtitle: Text('$sensores\n${[v.texto, ...extras].join(' · ')}'),
        isThreeLine: true,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(falha ? Icons.cable : v.icone, color: falha ? Colors.deepOrange : v.cor),
            PopupMenuButton<bool>(
              enabled: !ocupado && estado != null,
              tooltip: 'Isolar ou reativar',
              onSelected: aoIsolar,
              itemBuilder: (_) => [
                if (isolada)
                  const PopupMenuItem(value: false, child: Text('Reativar a zona'))
                else
                  const PopupMenuItem(value: true, child: Text('Isolar a zona')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Liga/desliga a contramedida automática e ajusta o limiar de risco.
class _CartaoIa extends StatelessWidget {
  final Stream<List<Map<String, dynamic>>> stream;
  const _CartaoIa({required this.stream});

  Future<void> _salvar(BuildContext context, Map<String, dynamic> campos) async {
    try {
      await Supabase.instance.client.from('ia_config').update(campos).eq('id', 1);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erro ao salvar: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: stream,
      builder: (context, snap) {
        final cfg = (snap.data?.isNotEmpty ?? false) ? snap.data!.first : null;
        if (cfg == null) {
          return const Card(
            child: ListTile(
              leading: Icon(Icons.psychology_outlined),
              title: Text('IA de risco não configurada'),
              subtitle: Text('Rode backend/sql/004_ia.sql no Supabase.'),
            ),
          );
        }
        final ativa = cfg['ativa'] == true;
        final limiar = (cfg['limiar'] as num?)?.toDouble() ?? 0.8;
        final treino = cfg['treinado_em'] == null ? 'modelo inicial' : 'treinada ${dataHora(cfg['treinado_em'])}';
        return Card(
          child: Column(
            children: [
              SwitchListTile(
                secondary: const Icon(Icons.psychology),
                title: const Text('Disparar sozinha quando o risco for alto'),
                subtitle: Text('Antecipa o alarme sem esperar o atraso · $treino'),
                value: ativa,
                onChanged: (v) => _salvar(context, {'ativa': v}),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: Row(
                  children: [
                    const Text('Dispara a partir de'),
                    const SizedBox(width: 12),
                    Expanded(
                      child: SegmentedButton<double>(
                        showSelectedIcon: false,
                        segments: [
                          for (final l in const [0.6, 0.7, 0.8, 0.9])
                            ButtonSegment(value: l, label: Text('${(l * 100).round()}%')),
                        ],
                        selected: {const [0.6, 0.7, 0.8, 0.9].reduce((a, b) => (a - limiar).abs() <= (b - limiar).abs() ? a : b)},
                        onSelectionChanged: (s) => _salvar(context, {'limiar': s.first}),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
