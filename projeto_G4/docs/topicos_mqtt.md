# Tópicos MQTT — G4

Broker: EMQX Cloud Serverless, plano gratuito (TLS na porta 8883; WebSocket com TLS na 8084). O HiveMQ Cloud deixou de ter plano gratuito para clusters novos.
Todos os tópicos começam com o prefixo `g4/`. As mensagens são JSON em UTF-8, com horário `ts` em ISO 8601 UTC.
Quem publica o lado da casa é a ESP32. Até ela chegar, quem faz esse papel é `backend/simulador/central_falsa.py`.

| Tópico | Quem publica | Retido | QoS | Conteúdo |
|---|---|---|---|---|
| `g4/esp/status` | ESP32 (e o broker, pelo testamento) | sim | 1 | `online` ou `offline` (texto puro) |
| `g4/central/estado` | ESP32 | sim | 1 | `{"estado": "ARMADO", "atraso_s": 10, "ts": ...}` |
| `g4/zona/<n>/estado` (n = 1 a 4) | ESP32 | sim | 1 | `{"estado": "AL_NORMAL", "falha": false, "pronta": false, "s1": 1, "s2": 1, "ts": ...}` |
| `g4/evento` | ESP32 | não | 1 | `{"id": uuid, "tipo": ..., "zona": 3 ou null, "detalhe": ..., "origem": ..., "ts": ...}` |
| `g4/cmd` | app / backend | não | 1 | `{"cmd": "ISOLAR", "zona": 1, "id": uuid, "origem": "voz:<usuário>"}` |
| `g4/cmd/resposta` | ESP32 | não | 1 | `{"id": mesmo id, "cmd": ..., "ok": true/false, "motivo": ..., "ts": ...}` |

**Valores**
- `central/estado.estado`: `DESARMADO`, `TEMPO_SAIDA`, `ARMADO`, `ATRASO`, `ALARME` (são os mesmos códigos 0 a 4 do protocolo com o FPGA).
- `zona/<n>/estado.estado`: `ISOLADA`, `MONITORA`, `VIGIA`, `CONFIRMA`, `AL_NORMAL`, `AL_DEG`.
- `evento.tipo`: `ARMADO`, `DESARMADO`, `ZONA_VIOLADA`, `ALARME`, `SENSOR`, `FALHA`, `FALHA_RESOLVIDA`, `RECONHECIDO`, `ZONA_ISOLADA`, `ZONA_ATIVA`, `ESP_REINICIADA`.
- `cmd.cmd`: `ARMAR`, `DESARMAR`, `RECONHECER`, `DISPARAR`, `ISOLAR` e `REATIVAR` (esses dois com `zona` de 1 a 4).
- `cmd.origem`: `app:<usuário>` (botão), `voz:<usuário>` (microfone) ou `ia` (modelo de risco).

**Por que assim**
- **Estado retido, evento não retido.** Quem abre o app agora recebe na hora o último estado de cada zona,
  sem esperar. Eventos são histórico, e quem guarda o histórico é o banco, não o broker.
- **Testamento (Last Will).** A ESP registra `offline` ao conectar. Se ela cair sem avisar, o próprio broker
  publica `offline`, e o app consegue mostrar "central sem internet".
- **`id` em comando e resposta.** O app sabe qual resposta é do comando que ele mandou e mostra, por exemplo,
  "arme recusado: zona 2 não pronta".
- **QoS 1.** A mensagem é entregue pelo menos uma vez. Por isso o `id` do evento serve para o banco ignorar
  uma mensagem duplicada.

**Usuários no broker (um por cliente)**: `g4-simulador`, `g4-esp32`, `g4-backend`, `g4-webapp`.
As senhas ficam no `.env` (simulador, backend) e no `esp32/secrets.h`, nunca no GitHub.
