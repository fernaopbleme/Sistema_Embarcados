# App Flutter (web e Android)

Login, painel das 4 zonas em tempo real, armar, desarmar, reconhecer falhas, comando por voz, controle da
IA e histórico. O app fala **só com o Supabase** (chave pública `anon` + login); quem fala com o MQTT é o
backend. Por isso nenhuma senha do broker fica no navegador.

Publicado em **https://fernaopbleme.github.io/Sistema_Embarcados/** pelo workflow
`.github/workflows/app-web.yml`, a cada mudança nesta pasta na `main`.

## Rodar no computador

```bash
cd app
flutter pub get
cp config.example.json config.json      # preencha SUPABASE_URL e SUPABASE_ANON_KEY (fica fora do Git)
flutter run -d chrome --dart-define-from-file=config.json
```

Android: `flutter build apk --dart-define-from-file=config.json`.

## Arquivos

| Arquivo | O que faz |
|---|---|
| `lib/main.dart` | inicia o Supabase e escolhe login ou painel |
| `lib/estados.dart` | traduz os códigos da central e das zonas em texto, cor e ícone |
| `lib/voz.dart` | grava o áudio (segure para falar) e chama a função `voz-comando` |
| `lib/telas/login.dart` | entrada com e-mail e senha |
| `lib/telas/inicio.dart` | barra de cima e navegação Painel / Histórico |
| `lib/telas/painel.dart` | estado em tempo real, botões de comando, voz, chave e limiar da IA |
| `lib/telas/historico.dart` | últimos eventos, rótulo "foi invasão / alarme falso" e botão "Treinar a IA" |
| `test/widget_test.dart` | testes de tradução de estados e da interpretação de voz |

## Como o painel decide o que mostrar

- **Armar** só fica ativo com a central desarmada; **Reconhecer falhas** só com a central desarmada.
- Uma zona com DEG aparece como "FALHA no cabo ou sensor"; depois de um alarme degradado, a marca fica
  até alguém reconhecer, e enquanto isso a FPGA recusa o arme remoto.
- Se a ESP32 cair, o broker publica `offline` e o painel mostra a central sem internet.
