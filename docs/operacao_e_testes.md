# Operação na placa e testes

A Basys 3 é o teclado e o visor da central: as chaves configuram, três botões operam, o display mostra a
central e uma zona por vez, e os LEDs mostram as 4 zonas ao mesmo tempo. Para o uso normal bastam as
chaves SW0 a SW3 e o BTNC.

## 1. Chaves (a SW0 fica na ponta direita)

| Chave | Função | Ligada | Desligada |
|---|---|---|---|
| SW0 a SW3 | habilita as zonas 1 a 4 | zona ativa | zona isolada (estado 0) |
| SW5 SW4 | zona mostrada no display e testada | 00 = Z1, 01 = Z2, 10 = Z3, 11 = Z4 | |
| SW6 | modo teste da zona selecionada | SW7 e SW8 no lugar dos sensores | sensores reais |
| SW7, SW8 | sensor A e sensor B simulados (só no modo teste) | sensor ativo | repouso |
| SW9 | injeta falha na zona selecionada | zona em falha | normal |
| SW10 | tempo para o 2º sensor confirmar (Tcorr) | 3 s | 100 ms |
| SW12 SW11 | atraso de entrada | 00 = 0 s, 01 = 5 s, 10 = 15 s, 11 = 120 s | |

SW6 a SW9 valem só para a zona escolhida em SW5 e SW4: dá para testar uma zona sem mexer nas outras.
O firmware da ESP32 está ajustado para a SW10 ligada (`TCORR_MS = 3000`): é a posição para usar com o site.

## 2. Botões

| Botão | Função |
|---|---|
| BTNC (centro) | arma e desarma; é também o que tira a central do disparo |
| BTNL (esquerda) | reconhece: apaga a marca de degradado das zonas em repouso |
| BTNU (cima) | reset geral: volta tudo ao início e refaz o diagnóstico das zonas |

O BTNC arma mesmo com zona em DEG (quem está na placa vê o display); o arme pelo site é recusado nesse
caso.

## 3. Display e LEDs

| Dígito (da esquerda) | Mostra |
|---|---|
| 1º | **d** desarmada, **A** armada, **U** disparo (ou alarme na zona selecionada) |
| 2º | **t** com o modo teste ligado; apagado no uso normal |
| 3º | número da zona selecionada (1 a 4) |
| 4º | estado dessa zona (0 a 5); **ponto aceso** = falha ou degradado |

| Estado | Nome | Significado |
|---|---|---|
| 0 | ISOLADA | chave da zona desligada (o ponto fica sempre aceso) |
| 1 | MONITORA | central desarmada, zona em diagnóstico, ou um sensor ainda ativo |
| 2 | VIGIA | armada e pronta, sensores em repouso |
| 3 | CONFIRMA | um sensor disparou, esperando o segundo |
| 4 | AL_NORMAL | os dois sensores confirmaram |
| 5 | AL_DEG | só um sensor, ou zona com falha |

| LED | Mostra |
|---|---|
| LD0 a LD3 | alarme das zonas 1 a 4 |
| LD4 a LD7 | falha ou degradado das zonas 1 a 4, sem depender da zona selecionada |
| LD8 | sirene |
| LD9, LD10 | contramedidas (estrobo e cerca) |

Exemplos: `d 1 1` com o ponto apagado = desarmada, zona 1 monitorando, tudo certo. `A 3 2` = armada,
zona 3 vigiando. `U 4 5.` = disparo causado pela zona 4, com um sensor só.

## 4. Como as máquinas decidem

**Zona** (`mef_zona.vhd`, uma por zona):

- ISOLADA → MONITORA: a chave da zona foi ligada com a central desarmada. Ligada com a central já armada,
  a zona só entra no próximo desarme.
- MONITORA → VIGIA: central armada, diagnóstico concluído (30 s na Z1 para o PIR aquecer; 2 a 3 s nas
  outras) e os dois sensores em repouso. Um sensor travado em 1 prende a zona em MONITORA.
- VIGIA → CONFIRMA: um sensor disparou; começa a contar o Tcorr.
- CONFIRMA → AL_NORMAL: o segundo sensor veio antes do fim do Tcorr.
- CONFIRMA → AL_DEG: o Tcorr acabou sem o segundo sensor, ou a zona tem falha.
- Qualquer estado → MONITORA: a central foi desarmada. Depois de um AL_DEG, a zona continua com DEG = 1
  até alguém reconhecer (BTNL ou "Reconhecer falhas" no site).

**Central** (`mef_central.vhd`):

```
DESARMADA --BTNC ou ARMAR--> ARMADA --zona em alarme--> ATRASO --tempo--> DISPARO
                                      (atraso 0 s: direto a DISPARO)
qualquer estado --DISPARAR remoto (pânico ou IA)--> DISPARO
DISPARO --BTNC, DESARMAR ou BTNU--> DESARMADA
```

O disparo é travado: um invasor que sai da frente do sensor não desliga a sirene.

**Condicionamento** (`condiciona_sensor.vhd`, valores no `top_g4.vhd`):

| Sensor | Pino | Ativo quando | Filtro | Retenção | Travado após |
|---|---|---|---|---|---|
| PIR | JA1 | saída em 1 | 20 ms | 0 (o módulo já segura) | 60 s |
| Vibração | JA2 | saída em 1 | 100 µs | 1 s | 10 s |
| Microfone | JC1 | D0 em 1 | 100 µs | 500 ms | 10 s |
| Reed | JC10 | contato aberto (pull-up, 1) | 20 ms | 500 ms | 30 s |
| Toque | JXADC7 | saída em 1 | 20 ms | 1 s | 30 s |
| Laser | JXADC8 | feixe cortado (LDR no escuro, 1) | 1 ms | 1 s | 10 s |
| Força | JB4 | D0 em 0 (invertido) | 20 ms | 1 s | 30 s |
| Ultrassom | JB1 / JB8 | eco de 120 a 580 µs (2 a 10 cm), 2 vezes seguidas | — | — | sem eco por 5 ciclos (300 ms) |

## 5. Gravar a placa

Gerar o bitstream e gravar pelo cabo ou na flash (para ligar sem computador): [`fpga/README.md`](../fpga/README.md).
Depois de gravar, confira a data do `.bit`/`.bin` em `vivado_g4/g4_completo.runs/impl_1/`: um bitstream
velho foi a causa de duas zonas "mortas" na bancada.

## 6. Roteiro de teste

Em camadas, da mais barata de corrigir à mais cara:

1. **Simulação:** `fpga/sim/tb_ponte.vhd` no GHDL, 7 cenários (zonas desligadas, alarme real na Z1,
   pânico com a central desarmada, zona degradada e reconhecimento remoto, arme recusado com zona em
   falha, ruído de 300 ns nas linhas de comando). Tem que dar `FIM: 0 erro(s)`.
2. **Pinagem:** Vivado > Open Implemented Design > I/O Ports, comparado com
   [`montagem_eletrica.md`](montagem_eletrica.md).
3. **Continuidade e tensão:** fio a fio com o multímetro; cada sensor medido no pino da Basys em repouso e
   ativo (é o que define a polaridade).
4. **Zona por zona:** só a chave da zona ligada. Armar, ativar um sensor (estado 3, depois 5), desarmar,
   reconhecer (BTNL). Com a SW10 ligada, os dois sensores juntos (estado 4).
5. **Modo teste:** SW6 ligada, SW7 e SW8 no lugar dos sensores; SW9 injeta falha (ponto aceso).
6. **Ultrassom sozinho:** `esp32/ferramentas/teste_ultrassom` mostra a distância no Monitor Serial.
7. **Sistema completo:** todas as zonas, ESP32 com a ponte, armar e desarmar pelo site, disparo, aviso no
   celular e "Reconhecer falhas".

## 7. Problemas encontrados e correções

| Sintoma | Causa | Correção |
|---|---|---|
| Site com zonas "violadas" e o botão Armar bloqueado | fio do ACK fora do JB7: a FPGA esperava o ACK para sempre e a ESP32 nunca recebia as 4 zonas | GPIO23 (com 330 Ω) recolocado no JB7 |
| Zona 4 presa no estado 1 | módulo de força invertido: D0 = 3,1 V solto e 0,9 V apertado | `G_INVERTE_F = true` (PR #17) |
| Zona 3 presa e o toque sem efeito | LDR dá 0 V com o laser chegando; o código lia "feixe cortado" o tempo todo | `G_INVERTE_OPT = false` (PR #16); cobrir o receptor e ver a zona armar provou a causa |
| Toque não disparava | fio do I/O do TTP223 solto no sensor | reconectado; com o fio no 3,3 V a zona respondia, o que isolou o defeito |
| Zonas 3 e 4 sem resposta com a fiação certa | bitstream antigo, de antes da reorganização dos pinos (PR #15) | projeto recriado pelo script Tcl e bitstream novo, conferido em I/O Ports |
| Vibração sempre desligada | mau contato no fio do D0 | conexão refeita |
| Trilho de 3,3 V em 2,6 V | PIR e HC-SR04 no 3,3 V do Pmod | movidos para o 5 V do VIN, com divisor no ECHO |
| Relé sempre ligado | módulo acionado em nível baixo, saída da FPGA em 0 V no repouso | estágio com NPN 2N2222 entre o JXADC2 e o IN do relé |
| LED da cerca aceso direto, sem piscar | pino 1 do 555 sem GND; depois, C1 de 15,6 nF (rápido demais para ver) | GND ligado; C1 trocado por 22 µF (≈ 1 Hz) |
| Flash não grava: "Part selected s25fl032p, but part mx25l3233f detected" | a placa tem outra flash | escolher `mx25l3233f-spi-x1_x2_x4` |
| Push do ntfy parou: `429 daily message quota reached` | sem login, o ntfy.sh conta a cota por IP, e o IP das Edge Functions é dividido | segredo `NTFY_TOKEN` com uma conta grátis |

**Marca de degradado depois de um teste é esperada.** Disparando sensores à mão com a SW10 em 100 ms, o
segundo sensor quase nunca chega a tempo e a zona termina em AL_DEG. "Reconhecer falhas" no site (ou BTNL)
limpa a marca.

**Lição:** a polaridade de um módulo se mede na bancada, não se tira do datasheet. Dois dos oito sensores
eram o contrário do esperado.
