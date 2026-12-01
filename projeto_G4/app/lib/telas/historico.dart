// historico.dart — G4
// Últimos 100 eventos (tabela eventos), em tempo real, do mais novo para o mais antigo.
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../estados.dart';

class TelaHistorico extends StatefulWidget {
  const TelaHistorico({super.key});

  @override
  State<TelaHistorico> createState() => _TelaHistoricoState();
}

class _TelaHistoricoState extends State<TelaHistorico> {
  late final Stream<List<Map<String, dynamic>>> _eventos = Supabase.instance.client
      .from('eventos')
      .stream(primaryKey: ['id'])
      .order('ts', ascending: false)
      .limit(100);

  IconData _icone(String? tipo) => switch (tipo) {
        'ZONA_VIOLADA' || 'ALARME' => Icons.warning,
        'ARMADO' => Icons.lock,
        'DESARMADO' => Icons.lock_open,
        'FALHA' => Icons.cable,
        _ => Icons.info_outline,
      };

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _eventos,
      builder: (context, snap) {
        if (snap.hasError) return Center(child: Text('Erro: ${snap.error}'));
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final lista = snap.data!;
        if (lista.isEmpty) return const Center(child: Text('Nenhum evento ainda.'));
        return ListView.separated(
          itemCount: lista.length,
          separatorBuilder: (_, __) => const Divider(height: 1),
          itemBuilder: (context, i) {
            final e = lista[i];
            final alerta = e['tipo'] == 'ZONA_VIOLADA' || e['tipo'] == 'ALARME';
            final origem = textoOrigem(e['origem'] as String?);
            return ListTile(
              leading: Icon(_icone(e['tipo'] as String?), color: alerta ? Colors.red : null),
              title: Text(textoEvento(e)),
              subtitle: Text([dataHora(e['ts']), if (origem.isNotEmpty) origem].join(' · ')),
            );
          },
        );
      },
    );
  }
}
