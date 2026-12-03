// link_fpga.h - Grupo G4
// Ligacao com o FPGA pelos pinos (docs/protocolo_fpga_esp.md):
//  * recebe os nibbles: interrupcao no REQ le DADOS/INICIO e responde ACK na hora
//    (o FPGA espera no maximo 2 ms; o loop() pode demorar mais que isso)
//  * envia comandos (codigo de 4 bits em ARM/DISARM/RECONHECE/EXT) com o handshake CMD_ACK/CMD_OK
//  * heartbeat: tarefa separada inverte o pino a cada 250 ms enquanto o loop() estiver vivo
#pragma once
#include <stdint.h>

namespace link_fpga {
    void inicia();
    // mensagem completa (endereco + valor); false se nao ha nenhuma na fila
    bool pega_mensagem(uint8_t& ender, uint8_t& valor);
    // codigo = COD_* de protocolo.h. 1 = aceito, 0 = recusado, -1 = o FPGA nao respondeu
    int comando(uint8_t codigo);
    bool modo_degradado();
    // o loop() chama a cada volta; se parar de chamar por 20 s, o heartbeat para
    // e o FPGA reinicia a ESP
    void loop_vivo();
}
