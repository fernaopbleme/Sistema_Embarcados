// painel.dart — G4
// Estado da central e das 4 zonas em tempo real (tabela estado_atual) e botões de comando.
// Um comando vira uma linha em "comandos"; o backend leva até a central e grava a resposta.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../estados.dart';

class TelaPainel extends StatefulWidget {
  const TelaPainel({super.key});

  @override
  State<TelaPainel> createState() => _TelaPainelState();
}

class _TelaPainelState extends State<TelaPainel> {
  final _db = Supabase.instance.client;
  late final Stream<List<Map<String, dynamic>>> _estado =
      _db.from('estado_atual').stream(primaryKey: ['chave']);
  bool _enviando = false;

  Future<void> _comando(String cmd) async {
    final aviso = ScaffoldMessenger.of(context);
    setState(() => _enviando = true);
    try {
      final linha = await _db.from('comandos').insert({'cmd': cmd}).select('id').single();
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
        content: Text(ok ? '$cmd aceito' : '$cmd recusado: ${resposta['motivo'] ?? ''}'),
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
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: _enviando || estado != 'DESARMADO' ? null : () => _comando('ARMAR'),
                  icon: const Icon(Icons.lock),
                  label: const Text('Armar'),
                ),
                FilledButton.tonalIcon(
                  // Desarmar fica sempre disponível, exceto quando já está desarmada.
                  onPressed: _enviando || estado == 'DESARMADO' ? null : () => _comando('DESARMAR'),
                  icon: const Icon(Icons.lock_open),
                  label: const Text('Desarmar'),
                ),
                OutlinedButton.icon(
                  onPressed: _enviando || estado != 'DESARMADO' ? null : () => _comando('RECONHECER'),
                  icon: const Icon(Icons.task_alt),
                  label: const Text('Reconhecer falhas'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text('Zonas', style: texto.titleMedium),
            for (var n = 1; n <= 4; n++) _CartaoZona(n: n, dados: porChave['zona/$n']),
          ],
        );
      },
    );
  }
}

class _CartaoZona extends StatelessWidget {
  final int n;
  final Map<String, dynamic>? dados;
  const _CartaoZona({required this.n, required this.dados});

  @override
  Widget build(BuildContext context) {
    final v = visualZona(dados?['estado'] as String?);
    final falha = dados?['falha'] == true;
    final pronta = dados?['pronta'] != false;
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
        trailing: Icon(falha ? Icons.cable : v.icone, color: falha ? Colors.deepOrange : v.cor),
      ),
    );
  }
}
