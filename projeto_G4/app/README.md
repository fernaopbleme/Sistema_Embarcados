# App Flutter (web + Android) — responsável: Fernão

Login, painel das 4 zonas em tempo real, armar/desarmar/reconhecer e histórico.
Fala só com o Supabase (chave pública `anon` + login); quem fala com o MQTT é o backend.

## Primeira vez

```bash
cd ~/Downloads/EMBARCADOS/projeto_G4/app
flutter create --project-name alarme_g4 --org br.mackenzie.g4 --platforms web,android .
flutter pub add supabase_flutter
cp config.example.json config.json      # preencha URL e chave anon (config.json fica fora do Git)
```

## Rodar no Chrome

```bash
flutter run -d chrome --dart-define-from-file=config.json
```

| Arquivo | O que faz |
|---|---|
| `lib/main.dart` | Inicia o Supabase e escolhe login ou painel |
| `lib/estados.dart` | Traduz os códigos da central em texto, cor e ícone |
| `lib/telas/login.dart` | Entrada com e-mail e senha |
| `lib/telas/inicio.dart` | Barra de cima e navegação Painel / Histórico |
| `lib/telas/painel.dart` | Estado em tempo real e botões de comando |
| `lib/telas/historico.dart` | Últimos 100 eventos |
