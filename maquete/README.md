# Maquete modular (Projeto Final de Sistemas Embarcados, G4)

Casa 2×2 em grade de 20 cm. Cada cômodo é uma zona removível e se liga a um **hub central de cabos** (4 keystones RJ45). A **casa de máquinas** fica atrás da casa e tem dois módulos: eletrônica (Basys 3 + ESP32 + bornes) e potência de 12 V (fonte, 555 do estrobo, relé da cerca). Uma **cerca** de 2 fios corre sobre as paredes externas, em 24 isoladores, com 2 placas de identificação.

Base total ≈ 40 × 54 cm. Todas as peças cabem na Creality K1C (220 × 220 × 250 mm).

| Arquivo ou pasta | O que é |
|---|---|
| `maquete_g4.scad` | modelo paramétrico (OpenSCAD) de todas as peças; as medidas ficam no topo do arquivo |
| `stl/` | peças prontas para fatiar |
| `montagem/` | desenhos de como prender cada sensor (PIR, módulo, FSR, reed, ESP32) |
| `previa_*.png`, `catalogo_pecas.png` | imagens do modelo montado e de cada peça |

> **Montagem final (10/12/2026).** Este guia foi escrito como plano; a maquete apresentada difere em
> quatro pontos:
> - Os módulos ficam só encostados lado a lado, sem chave borboleta.
> - Cada zona chega por um cabo de rede até o seu Pmod, e cada fio vai direto no jumper do sensor. O pino
>   PRESENÇA do RJ45 não é usado: a FPGA final detecta falha pelo sensor travado, não pelo cabo.
> - O relé da cerca é acionado por um NPN 2N2222 (sem optoacoplador), e um NE555 com TIP122 faz a cerca
>   pulsar perto de uma vez por segundo.
> - A ligação de cada fio (etiquetas 1a a 4g), os pinos usados e a alimentação de cada sensor estão em
>   [`docs/montagem_eletrica.md`](../docs/montagem_eletrica.md). As tabelas de pinagem e de orçamento de
>   pinos da seção 4 ficam como registro do plano.

![montagem](previa_montagem.png)

![porta e barreira](previa_porta_barreira.png)

![kits de paredes](previa_kits_paredes.png)

## 1. Zonas do G4

| Zona | Cômodo | Par G4 | Onde fica cada sensor |
|---|---|---|---|
| Z1 | noroeste (C1) | **P + V** – PIR + vibração | PIR no alto da parede com capuz (limita o campo); SW-420 parafusado na porta (impacto/arrombamento) |
| Z2 | nordeste (C2) | **M + R** – microfone + reed | Reed MC-38: o sensor vai no berço do batente e o ímã na marca da porta, os dois com a fita dupla-face deles; sensor de som no `suporte_modulo` |
| Z3 | sudoeste (C3) | **C + O** – capacitivo + barreira óptica | TTP223 atrás da placa de toque da porta (1 mm de parede); laser KY-008 no `suporte_laser` e módulo LDR no `suporte_ldr`, com o feixe atravessando a entrada por dentro, a 17 mm da parede e 35 mm do piso |
| Z4 | sudeste (C4) | **F + U** – força + ultrassom | FSR402 no tapete da entrada (`tapete_fsr`), ligado no lugar do LDR de um módulo LDR (o comparador), que vai no `suporte_modulo`; HC-SR04 na parede oposta à porta |

Todas as portas são iguais e já trazem os alojamentos de todos os sensores. Os que não forem usados não atrapalham.

## 2. Lista de impressão

Os arquivos `parede_*.stl` avulsos continuam na pasta, para reimprimir uma parede só. Imprima primeiro o **`teste_encaixe.stl`** (cerca de 40 min). Ele testa a chave borboleta, o trilho com a tira de parede, o painel do keystone, o furo M3 e o pé. Se algo ficar justo ou folgado, ajuste `KC`, `SLOT` ou `KS_W/KS_H` no `.scad` e gere de novo.

| Arquivo | Qtd | Material | Observação |
|---|---|---|---|
| piso_Z1 … piso_Z4 | 1 de cada | PLA | 199,4 × 199,4 mm. Piso na mesa, pilares para cima, sem suporte. **v3 (04/12)**: sem os recortes da chave nas bordas (módulos encostados) e 2 pés afastados das bordas. Os pisos impressos antes funcionam igual: os recortes só ficam vazios |
| kit_paredes_internas | 1 | PLA | as 8 paredes internas em pé, ligadas por pontes finas; aba de 5 mm |
| kit_paredes_externas | 1 | PLA | as 4 com porta e as 4 com janela em pé; aba de 5 mm |
| kit_paredes_*_meio | opcional | PLA | metade de cada kit (paredes de 2 cômodos, cerca de 350 g os dois juntos), para quando o rolo não tem os 700 g do kit inteiro |
| porta | 4 | PLA | face interna na mesa |
| hub + tampa_hub | 1 + 1 | PLA | hub em pé |
| base_eletronica, base_potencia | 1 + 1 | PLA | módulos da casa de máquinas |
| isolador_cerca | 24 | PLA | 3 por parede externa |
| placa_cerca | 2 | PLA | "CERCA ELÉTRICA", por fora, nas paredes com janela do Z3 e do Z4 |
| bandeja_basys | 1 | PLA | Basys 3 a 8 mm do piso, sai inteira com a placa |
| chave | opcional | PLA | **não usada desde 04/12**: os módulos ficam só encostados lado a lado (`CHAVE = false` no `.scad`, que tira os recortes das bordas). Para voltar aos encaixes, `CHAVE = true` |
| pe | 54 | PLA | 10 por cômodo + 7 por módulo. Cole feltro ou EVA embaixo, pelo menos no Z1, para o SW-420 não disparar com batidas na mesa |
| suporte_pir + capuz_pir | 1 + 1 | PLA | Z1 |
| suporte_modulo | 3 | PLA | SW-420 (Z1), KY-038 (Z2) e LM393 do FSR (Z4) |
| suporte_laser + suporte_ldr | 1 + 1 | PLA | Z3: laser KY-008 amarrado com abraçadeira; módulo LDR em pé, preso por M3, com tubo contra a luz ambiente |
| suporte_ultrassom | 1 | PLA | Z4 – a placa desliza por cima entre os trilhos |
| tapete_fsr_base + tapete_fsr_tampa | 1 + 1 | PLA | Z4 |
| berco_esp32 | 1 | PLA | ESP32 com espaço próprio; 2 parafusos M3 na grade da `base_eletronica` |
| suporte_estrobo | 1 | PLA | teste o calor do dissipador antes; PLA amolece perto de 60 °C |

Os suportes de sensor já saem na orientação de impressão e encaixam por cima de qualquer parede. **`suporte_laser`, `suporte_ldr`, `suporte_ultrassom` e `suporte_pir` precisam de suporte de impressão** (no Orca: só nessas peças, tipo árvore, "somente na mesa"): têm partes em balanço (prateleira e guia do laser, tubo do LDR, prateleira e trilhos do ultrassom, pinos do PIR). As demais peças imprimem sem suporte.

## 3. Ferragens

- Parafusos M3 × 8 a 12 mm com porca (cerca de 20). O piso tem furos M3 numa grade de 20 mm
- 2 parafusos M2 × 20 (PIR)
- Abraçadeiras finas (laser KY-008)
- Filamento de 1,75 mm como pino das dobradiças (um pedaço de 100 mm por porta, inserido pelo topo da parede)
- 4 keystones RJ45 fêmea e cabo de rede (um plugue por cômodo)
- Fio de cobre ou aço de até 1 mm para a cerca (cerca de 3,5 m para 2 voltas)
- Optoacoplador (ex.: PC817), transistor, relé de 12 V com diodo, LED "cerca ativa" com resistor

## 4. Pinagem do RJ45 (T568B), igual em todas as zonas (plano)

| Pino | Cor | Função | Z1 | Z2 | Z3 | Z4 |
|---|---|---|---|---|---|---|
| 1 | branco-laranja | +5 V | PIR | – | – | HC-SR04 |
| 2 | laranja | GND | | | | |
| 3 | branco-verde | +3,3 V | SW-420 | KY-038 | TTP223, barreira | LM393 |
| 4 | azul | S1 | PIR | KY-038 DO | TTP223 | FSR (saída do LM393) |
| 5 | branco-azul | S2 | SW-420 | reed | barreira | TRIG |
| 6 | verde | S3 | – | – | – | ECHO (**5 V → divisor para 3,3 V na central**) |
| 7 | branco-marrom | PRESENÇA | jumper ao GND no plugue | ← | ← | ← |
| 8 | marrom | GND | | | | |

**PRESENÇA:** na central, o pino 7 tem pull-up. Se o cabo da zona for desconectado, a linha sobe e a MEF da zona vai para falha/DEG. Esse é o teste de "desconexão supervisionada" do roteiro de falhas.

Alimente KY-038, SW-420, TTP223 e LM393 com 3,3 V, para que a saída já chegue em 3,3 V. O PIR precisa de pelo menos 4,5 V na alimentação, mas a saída dele é de 3,3 V. O único sinal de 5 V é o ECHO do ultrassom.

### Orçamento de pinos da Basys 3 (4 Pmods = 32 I/O)

| Grupo | Pinos |
|---|---|
| Sensores (Z1 2, Z2 2, Z3 2, Z4 3) | 9 |
| Presença das 4 zonas | 4 |
| Atuadores (sirene/buzzer, estrobo, cerca + reserva) | 4 |
| Interface com a ESP32 (DADOS + REQ/ACK, MODO_DEGRADADO, ARM_REQ, DISARM_REQ, CMD_ACK + resultado, heartbeat, EN) | ~13 |
| **Total** | **~30 de 32** |

O orçamento está no limite. Se faltar pino, serialize o barramento DADOS.

## 5. Montagem

1. Encaixe os pés por baixo de cada piso e de cada módulo.
2. Alinhe os pisos na grade, encostados lado a lado (as chaves borboleta são opcionais: `CHAVE = true` no `.scad`).
3. Coloque o hub no centro, apoiado na mesa. Os cabos de cada zona sobem pelo furo do piso ao lado do hub e entram no keystone identificado (Z1 a Z4). Por baixo do hub, 4 cabos seguem sob os pisos até a `base_eletronica`.
4. Desça as paredes nas ranhuras dos pilares. As externas (184,8 mm) vão nos lados de fora e as internas (148,8 mm) nos lados vizinhos.
5. Porta: posicione a porta no vão e passe o filamento pelo furo do topo da parede até a soleira.
6. Encaixe os suportes por cima das paredes. Os fios descem pelos furos de 14 mm do piso.
7. A Basys 3 vai na `bandeja_basys`. Para levá-la ao laboratório, solte os 4 cabos Pmod e o USB e tire a bandeja inteira.

**Para remover uma zona:** desarme, desligue a chave da zona (SW0 a SW3), solte o RJ45 no hub e levante o cômodo. Ao reconectar, ligue a chave de novo: a zona refaz o diagnóstico sozinha.

## 5.1 Como montar cada sensor no suporte

Prévias: `previa_sensores.png` (todos), `previa_ultrassom.png` e `previa_ultrassom_corte.png` (ultrassom de perto) e
`previa_barreira_placas.png` (laser + LDR na parede da porta).
Passo a passo com desenho montado e explodido: pasta `montagem/` (PIR, módulos, FSR, reed e ESP32).

**Todos os suportes (o clipe).** A peça sai deitada da impressora. Em pé, a parte de cima é uma "ponte"
que apoia no topo da parede, a aba curta fica do lado de fora e a placa comprida do lado de dentro do
cômodo. Ela desce por cima de qualquer parede e não precisa de cola.

| Sensor | Suporte | Como montar |
|---|---|---|
| PIR HC-SR501 (Z1) | `suporte_pir` + `capuz_pir` | A placa vai na frente dos 2 pinos, com a lente para o cômodo. Os furos da placa (a 28 mm) entram nos pinos: use parafuso M2 ou aqueça a ponta do pino com o ferro e amasse. Jumpers e potenciômetros ficam para trás, no espaço de 16 mm. O capuz entra por pressão na lente e estreita o campo de visão para não pegar o cômodo vizinho. |
| Ultrassom HC-SR04 (Z4) | `suporte_ultrassom` (v2) | Segure a placa com os "olhos" para o cômodo e os 4 pinos para baixo. Desça por cima, entre os dois trilhos, até apoiar na prateleira. As bordas da placa correm num canal de 3,6 mm (placa + soldas + CIs de trás), que só toca 1 mm da borda por trás, e atrás dela fica tudo livre. Os pinos passam pelo rasgo da prateleira e os jumpers se ligam por baixo. Não precisa de parafuso. Corte visto de cima: `previa_ultrassom_corte.png`. Se ainda travar, aumente `HC_T` no `.scad`. |
| Vibração SW-420 (Z1), som KY-038 (Z2), comparador LM393 do FSR (Z4) | `suporte_modulo` (um para cada) | Parafuso M3 pelo furo da placa no ressalto do suporte (o parafuso abre a rosca no plástico). A placa fica pendurada, com os pinos para baixo e o potenciômetro para o cômodo. Uma abraçadeira passa pelos 2 rasgos de baixo e prende a placa. |
| Laser KY-008 (Z3) | `suporte_laser` | A placa deita na cavidade da prateleira, com a cabeça do laser no furo. A abraçadeira passa pelos 2 rasgos. Vai de um lado da porta. |
| Módulo LDR (Z3) | `suporte_ldr` | A placa fica em pé, encostada na aleta, com o LDR para o lado do laser e os pinos para cima. Um M3 no rasgo vertical permite subir ou descer 2,5 mm até o feixe cair no tubo. Vai do outro lado da porta. |
| FSR402 (Z4) | `tapete_fsr_base` + `tapete_fsr_tampa` | Prenda a base no piso com 4 M3 (cabeça no rebaixo). O disco do FSR assenta no rebaixo central e o rabicho sai pelo canal. A tampa entra nos 4 pinos e fica solta, apoiada no FSR: quem pisa aperta o sensor. |
| Toque TTP223 (Z3) | `porta` | Lado "TOUCH" encostado no fundo da cavidade atrás do círculo. Cola quente só nas bordas. |
| Reed MC-38 (Z2) | `porta` + parede | Sensor no batente e ímã na porta, lado a lado, com fita dupla-face de espuma. |
| ESP32 | `berco_esp32` | Aparafuse o berço com 2 M3 na grade da `base_eletronica`. Ligue os jumpers nos pinos **antes**. A ponta da antena entra sob a trava, e a ponta do USB desce sobre o apoio (um pingo de cola quente segura). Os fios saem pelas laterais abertas. Meça a placa e ajuste `ESP_L` se não for o DevKit de 55 mm. |

## 6. Medidas para conferir com paquímetro

Todas as medidas estão no topo do `maquete_g4.scad`:

- `BL`, `BW`: placa Basys 3 (padrão 122 × 71,2 mm)
- `KS_W`, `KS_H`, `KS_PANEL`: recorte do keystone (marcas variam)
- `KY_*`, `LDR_*`, `BEAM_Y`, `BEAM_Z`: laser, módulo LDR e posição do feixe
- `MC_*`: reed MC-38 (27,3 × 13,5 × 9 mm)
- `HS`: dissipador do estrobo (padrão 40 × 40 mm)

Para gerar uma peça: `openscad -D 'part="piso"' -D 'zona=1' -o piso_Z1.stl maquete_g4.scad`

## 7. Segurança (conforme o material do professor)

- Cerca da maquete só em baixa tensão: a FPGA aciona um optoacoplador, que aciona o relé; o contato do relé liga 12 V ao fio da cerca e ao LED "cerca ativa". Num sistema real, esse contato iria na entrada de habilitação de um energizador comercial. Não monte gerador de alta tensão.
- 12 V e potência em cabo separado dos sinais. Nada de 12 V passando pelo RJ45 das zonas.
- O estrobo deve ficar confinado (saia do suporte voltada para baixo, dentro do cômodo).
