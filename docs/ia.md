# Inteligência artificial do alarme — G4

O professor pediu IA em dois papéis:

1. **converter áudio em comandos** (ex.: "desligar zona 1");
2. **tratar ações**: se um sensor dispara num momento com grande chance de ser invasão, o sistema aciona a
   contramedida sozinho.

As duas partes rodam na nuvem, sem servidor próprio. O FPGA continua sendo quem decide e aciona o alarme:
a IA só **pede** comandos, pelo mesmo caminho do app.

```
VOZ    app (microfone) ──WAV──> voz-comando ──> Gemini ──> {acao, zona} ──> app confirma ──> comandos ──> ESP32 ──> FPGA
RISCO  FPGA ──> ESP32 ──> g4/evento ZONA_VIOLADA ──> mqtt-entrada (regressão logística) ──> p ≥ limiar? ──> comando DISPARAR
TREINO morador marca "invasão"/"alarme falso" no Histórico ──> ia-risco (treina) ──> pesos em ia_config
```

## 1. Comando por voz

- **App**: botão grande no topo do Painel, que funciona como áudio de WhatsApp: **segure para falar, solte
  para enviar**, arraste o dedo para longe para cancelar (pedido do professor: numa emergência, falar é mais
  fácil que navegar no app). Grava PCM 16 bits, 16 kHz, mono (pacote `record`, igual no navegador e no
  Android), monta o WAV e manda em base64 para a Edge Function `voz-comando`. Também dá para digitar.
- **`voz-comando`**: confere o login e manda o áudio ao **Gemini** (plano gratuito do Google AI Studio, sem
  cartão) com instruções e um **esquema JSON**. A resposta é sempre
  `{transcricao, acao, zona, confianca}`, com `acao` ∈ ARMAR, DESARMAR, RECONHECER, ISOLAR, REATIVAR,
  DISPARAR ou NENHUMA.
- **Validação** (na função, não no modelo): ação fora da lista, ISOLAR/REATIVAR sem zona ou confiança
  abaixo de 50% viram NENHUMA. Com a FPGA atual, a ESP32 recusa ISOLAR e REATIVAR (a zona é isolada pela
  chave SW0 a SW3), e o app mostra o motivo.
- **Como um áudio de WhatsApp**: o botão grande do Painel é "segure para falar". **Soltou, o comando vai**,
  sem tela de confirmação, porque numa emergência falar é mais rápido do que mexer no app. Vale para
  todos os comandos: pânico ("socorro"), desarmar um alarme falso ("foi alarme falso", "fui eu"), isolar
  zona etc. Arrastar o dedo para longe do botão cancela.
- **Só pergunta quando não tem certeza**: com confiança abaixo de 75% o app mostra o que ouviu e pede
  "Executar?". Abaixo de 50% a função já descarta.
- **Por que é seguro sem confirmar**: o microfone só grava enquanto o morador, logado no app, segura o
  botão no próprio celular. Ninguém de fora consegue mandar um comando gritando pela janela.
- **Pânico** funciona até com a central desarmada (morador em casa): o FPGA arma e vai direto ao ALARME.

## 2. Risco de invasão (contramedida automática)

A cada `ZONA_VIOLADA`, a função `mqtt-entrada` calcula **p(invasão)** com uma **regressão logística**:

p = σ(b + w · x), com σ(z) = 1 / (1 + e^(−z))

| Atributo (x) | Por que importa |
|---|---|
| `hora_sin`, `hora_cos` | hora do dia num círculo (23h fica perto de 0h) |
| `madrugada` | 0h–6h: quase ninguém deveria estar entrando |
| `fim_de_semana` | rotina diferente |
| `z1`…`z4` | cada cômodo tem seu histórico (a porta de entrada dispara mais com moradores) |
| `zonas_seguidas` | várias zonas em 2 min = alguém andando pela casa |
| `dois_sensores` | os 2 sensores da zona confirmaram (AL_NORMAL) ou só 1 (AL_DEG) |
| `falsos_na_zona` | alarmes falsos marcados nessa zona nos últimos 30 dias |

- Se **p ≥ limiar** (padrão 80%), a IA está ligada e a central está ARMADA ou em ATRASO, a função cria um
  comando **DISPARAR** (`origem = 'ia'`). A ESP32 sobe ARM e DISARM juntos (JB2 + JB3) e a FPGA vai direto a
  DISPARO, sem esperar o atraso de entrada. No máximo 1 DISPARAR por minuto.
- O risco vai para o evento (`ia_score`, `ia_classe`, `ia_atributos`) e para o aviso no celular:
  "Zona 2 violada · IA: 91% de chance de invasão, alarme antecipado".
- O app tem a chave "Disparar sozinha" e o limiar (60/70/80/90%). Desligada, a IA só calcula e mostra.
- **Segurança**: a IA nunca desarma nem isola nada; ela só pode antecipar o alarme. Se a IA falhar, o
  evento é salvo e avisado normalmente, e o FPGA segue o atraso de sempre.

## 3. Treino (como a IA aprende)

A função `ia-risco` treina por **descida do gradiente com regularização L2** e grava os pesos em `ia_config`:

1. **600 exemplos iniciais** gerados a partir da opinião do grupo (`OPINIAO_INICIAL` no código): madrugada
   e várias zonas aumentam o risco; 1 sensor só e alarmes falsos anteriores diminuem. É o que faz a IA
   funcionar no primeiro dia, antes de existir histórico.
2. **Rótulos do morador** (peso 5): no Histórico, cada violação tem "Foi invasão" / "Foi alarme falso".
3. **Rótulos fracos** (peso 1,5): violação seguida de desarme em até 90 s, sem alarme, é quase sempre o
   morador chegando em casa, então conta como "falso".

O botão "Treinar a IA" no Histórico roda o treino e mostra quantos rótulos entraram e a acurácia nos casos
reais. A resposta também lista os 5 atributos que mais pesam, para explicar a decisão.

**Exemplo do teste automático:** com 6 alarmes falsos marcados na zona 1 às 3h (um gato), o peso de `z1` cai
e a próxima violação da zona 1 às 3h fica abaixo do limiar: a IA para de antecipar o alarme ali, mas
continua avisando.

## 4. Arquivos

| Arquivo | O quê |
|---|---|
| `backend/sql/004_ia.sql` | colunas novas em `comandos` e `eventos`, tabela `ia_config`, permissões |
| `backend/supabase/functions/voz-comando` | áudio ou texto → Gemini → comando validado |
| `backend/supabase/functions/mqtt-entrada` | inferência do risco a cada violação e o DISPARAR |
| `backend/supabase/functions/ia-risco` | treino da regressão logística |
| `backend/supabase/teste/` | testes das 4 funções com servidores falsos (`deno run -A teste/teste_funcoes.ts`) |
| `app/lib/voz.dart`, `app/lib/telas/painel.dart`, `historico.dart` | microfone, confirmação, chave da IA, rótulos e treino |
| `fpga/src/mef_central.vhd` | DISPARAR na FPGA: ARM (JB2) + DISARM (JB3) juntos levam a central direto a DISPARO |
