// inicio.dart — G4
// Moldura depois do login: barra de cima (Telegram, sair) e navegação Painel / Histórico.
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'historico.dart';
import 'painel.dart';

// Nome do bot (sem @), de config.json.
const telegramBot = String.fromEnvironment('TELEGRAM_BOT');

class TelaInicio extends StatefulWidget {
  const TelaInicio({super.key});

  @override
  State<TelaInicio> createState() => _TelaInicioState();
}

class _TelaInicioState extends State<TelaInicio> {
  int _aba = 0;

  /// Gera um código de uso único, grava no perfil e abre o bot com ele.
  /// O bot só liga este chat a quem estava logado no app e gerou o código.
  Future<void> _ligarTelegram() async {
    final aviso = ScaffoldMessenger.of(context);
    if (telegramBot.isEmpty) {
      aviso.showSnackBar(const SnackBar(content: Text('Falta TELEGRAM_BOT no config.json.')));
      return;
    }
    final rnd = Random.secure();
    final codigo = List.generate(32, (_) => rnd.nextInt(16).toRadixString(16)).join();
    final db = Supabase.instance.client;
    try {
      await db.from('perfis').update({'telegram_token': codigo}).eq('id', db.auth.currentUser!.id);
      final ok = await launchUrl(Uri.parse('https://t.me/$telegramBot?start=$codigo'),
          mode: LaunchMode.externalApplication);
      if (!ok) throw Exception('não foi possível abrir o Telegram');
      aviso.showSnackBar(const SnackBar(
          content: Text('No Telegram, toque em "Iniciar" para receber os avisos.')));
    } catch (e) {
      aviso.showSnackBar(SnackBar(content: Text('Erro ao ligar o Telegram: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Alarme G4'),
        actions: [
          // Telegram e opcional: o botao so aparece se TELEGRAM_BOT estiver no config.json
          if (telegramBot.isNotEmpty)
            IconButton(
              tooltip: 'Avisos no Telegram',
              icon: const Icon(Icons.send),
              onPressed: _ligarTelegram,
            ),
          IconButton(
            tooltip: 'Sair',
            icon: const Icon(Icons.logout),
            onPressed: () => Supabase.instance.client.auth.signOut(),
          ),
        ],
      ),
      // IndexedStack mantém as duas abas vivas (o tempo real não reinicia ao trocar).
      body: IndexedStack(index: _aba, children: const [TelaPainel(), TelaHistorico()]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _aba,
        onDestinationSelected: (i) => setState(() => _aba = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), label: 'Painel'),
          NavigationDestination(icon: Icon(Icons.history), label: 'Histórico'),
        ],
      ),
    );
  }
}
