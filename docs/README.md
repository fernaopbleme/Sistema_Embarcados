# Documentação

Leia na ordem em que o dado anda: do sensor até a tela do app.

| Documento | Assunto |
|---|---|
| [`montagem_eletrica.md`](montagem_eletrica.md) | fio por fio: sensores de cada zona, ESP32, alimentação, divisor do ECHO, relé, 555 da cerca |
| [`operacao_e_testes.md`](operacao_e_testes.md) | chaves, botões, display e LEDs; regras das máquinas de estados; roteiro de teste; problemas encontrados e correções |
| [`protocolo_fpga_esp.md`](protocolo_fpga_esp.md) | como a FPGA e a ESP32 conversam: barramento REQ/ACK das zonas e comandos ARM/DISARM |
| [`topicos_mqtt.md`](topicos_mqtt.md) | tópicos e JSON entre a ESP32, o broker e o backend |
| [`arquitetura_software.md`](arquitetura_software.md) | nuvem: EMQX, Supabase, app, ntfy; por que o app não fala com o broker |
| [`ia.md`](ia.md) | comando por voz (Gemini) e risco de invasão (regressão logística) |

Cada pasta do código também tem o seu README: [`fpga/`](../fpga/README.md), [`esp32/`](../esp32/README.md),
[`backend/`](../backend/README.md), [`app/`](../app/README.md), [`maquete/`](../maquete/README.md).
