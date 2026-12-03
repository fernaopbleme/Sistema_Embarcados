// historico.dart — G4
// Últimos 100 eventos (tabela eventos), em tempo real, do mais novo para o mais antigo.
// Em cada violação aparece o risco calculado pela IA, e o morador pode marcar se foi
// invasão ou alarme falso. Esses rótulos treinam o modelo (função ia-risco).
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../estados.dart';

class TelaHistorico extends StatefulWidget {
  const TelaHistorico({super.key});

  @override
  State<TelaHistorico> createState() => _TelaHistoricoState();
}

class _TelaHistoricoState extends State<TelaHistorico> {
  final _db = Supabase.instance.client;
  late final Stream<List<Map<String, dynamic>>> _eventos =
      _db.from('eventos').stream(primaryKey: ['id']).order('ts', ascending: false).limit(100);
  bool _treinando = false;

  IconData _icone(String? tipo) => switch (tipo) {
        'ZONA_VIOLADA' || 'ALARME' => Icons.warning,
        'ARMADO' => Icons.lock,
        'DESARMADO' => Icons.lock_open,
        'FALHA' => Icons.cable,
        'ZONA_ISOLADA' => Icons.block,
        _ => Icons.info_outline,
      };

  Future<void> _rotular(String id, String? rotulo) async {
    final aviso = ScaffoldMessenger.of(context);
    try {
      await _db.from('eventos').update({
        'rotulo': rotulo,
        'rotulado_por': _db.auth.currentUser!.id,
        'rotulado_em': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', id);
      aviso.showSnackBar(SnackBar(
          content: Text(rotulo == null ? 'Rótulo removido.' : 'Anotado. Toque em "Treinar a IA" para ela aprender.')));
    } catch (e) {
      aviso.showSnackBar(SnackBar(content: Text('Erro ao salvar o rótulo: $e')));
    }
  }

  Future<void> _treinar() async {
    final aviso = ScaffoldMessenger.of(context);
    setState(() => _treinando = true);
    try {
      final r = await _db.functions.invoke('ia-risco', body: {'acao': 'treinar'});
      final m = (r.data as Map)['metricas'] as Map;
      final acc = m['acuracia_nos_reais'];
      aviso.showSnackBar(SnackBar(
        duration: const Duration(seconds: 6),
        content: Text('IA treinada com ${m['rotulados_pelo_morador']} rótulo(s) seu(s) e '
            '${m['rotulos_fracos']} desarme(s) logo depois da violação'
            '${acc == null ? '' : ' · acerta ${((acc as num) * 100).round()}% dos casos reais'}.'),
      ));
    } on FunctionException catch (e) {
      aviso.showSnackBar(SnackBar(content: Text('Falha no treino: ${e.details ?? e.status}')));
    } catch (e) {
      aviso.showSnackBar(SnackBar(content: Text('Falha no treino: $e')));
    } finally {
      if (mounted) setState(() => _treinando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _eventos,
      builder: (context, snap) {
        if (snap.hasError) return Center(child: Text('Erro: ${snap.error}'));
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final lista = snap.data!;
        return ListView.separated(
          itemCount: lista.length + 1,
          separatorBuilder: (_, __) => const Divider(height: 1),
          itemBuilder: (context, i) {
            if (i == 0) {
              return ListTile(
                leading: const Icon(Icons.psychology),
                title: const Text('IA de risco'),
                subtitle: const Text('Marque cada violação como invasão ou alarme falso e treine.'),
                trailing: FilledButton.tonal(
                  onPressed: _treinando ? null : _treinar,
                  child: Text(_treinando ? 'Treinando...' : 'Treinar a IA'),
                ),
              );
            }
            final e = lista[i - 1];
            final tipo = e['tipo'] as String?;
            final alerta = tipo == 'ZONA_VIOLADA' || tipo == 'ALARME';
            final origem = textoOrigem(e['origem'] as String?);
            final score = e['ia_score'] as num?;
            final rotulo = e['rotulo'] as String?;
            final linhas = [
              [dataHora(e['ts']), if (origem.isNotEmpty) origem].join(' · '),
              if (score != null) 'IA: ${(score * 100).round()}% de chance de invasão',
              if (rotulo != null) rotulo == 'invasao' ? 'Você marcou: invasão' : 'Você marcou: alarme falso',
            ];
            return ListTile(
              leading: Icon(_icone(tipo), color: alerta ? Colors.red : null),
              title: Text(textoEvento(e)),
              subtitle: Text(linhas.join('\n')),
              isThreeLine: linhas.length > 2,
              trailing: tipo != 'ZONA_VIOLADA'
                  ? null
                  : PopupMenuButton<String>(
                      tooltip: 'Foi invasão?',
                      icon: Icon(rotulo == null
                          ? Icons.label_outline
                          : rotulo == 'invasao'
                              ? Icons.gpp_bad
                              : Icons.verified_user),
                      onSelected: (v) => _rotular(e['id'] as String, v == 'limpar' ? null : v),
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'invasao', child: Text('Foi invasão')),
                        PopupMenuItem(value: 'falso', child: Text('Foi alarme falso')),
                        PopupMenuItem(value: 'limpar', child: Text('Tirar o rótulo')),
                      ],
                    ),
            );
          },
        );
      },
    );
  }
}
