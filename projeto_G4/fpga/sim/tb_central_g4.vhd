----------------------------------------------------------------------------------
-- tb_central_g4: teste do sistema completo (central_g4_top) com um modelo de
-- ESP32 que fala o protocolo (docs/protocolo_fpga_esp.md).
-- Tempos encolhidos por generics: 1 "ms" = 1 us, 1 "s" do atraso = 20 us.
-- Rodar: bash fpga/sim/rodar_tb_central_g4.sh   (mostra OK/ERRO de cada caso)
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity tb_central_g4 is
end tb_central_g4;

architecture sim of tb_central_g4 is
    signal clk  : std_logic := '0';
    signal sw   : std_logic_vector(15 downto 0) := (others => '0');
    signal btnC, btnU : std_logic := '0';
    signal led  : std_logic_vector(15 downto 0);
    signal an   : std_logic_vector(3 downto 0);
    signal seg7 : std_logic_vector(6 downto 0);
    signal dp   : std_logic;
    signal z1_pir, z1_vib, z1_pres, z2_mic, z2_reed, z2_pres : std_logic := '0';
    signal z3_toq, z3_pres, z4_fsr, z4_echo, z4_pres : std_logic := '0';
    signal z3_opt : std_logic := '1';          -- feixe recebido
    signal z4_trig, buzzer, estrobo_en, cerca_en : std_logic;
    signal esp_dados : std_logic_vector(3 downto 0);
    signal esp_req, esp_inicio, esp_modo_deg, esp_cmd_ack, esp_cmd_ok, esp_reset : std_logic;
    signal esp_ack, esp_arm_req, esp_disarm_req, esp_rec_req, esp_ext_req, esp_heartbeat : std_logic := '0';

    -- memoria do modelo da ESP: ultimo valor recebido em cada endereco
    type t_mem is array (0 to 15) of std_logic_vector(3 downto 0);
    signal mem   : t_mem := (others => "XXXX");
    signal n_msg : natural := 0;
    signal hb_on : boolean := true;
    signal perto : boolean := false;
    signal erros : natural := 0;
    signal fim   : boolean := false;
begin
    clk <= not clk after 5 ns when not fim;

    uut: entity work.central_g4_top
        generic map ( G_TICK_DIV => 100, G_CICLOS_SEG => 2_000, G_DIAG_Z1 => 50, G_DIAG => 20,
                      G_FILTRO => 20, G_FILTRO_RAP => 5, G_FILTRO_VIB => 5, G_US_CICLO => 2_000, G_US_PULSO => 10,
                      G_US_MIN => 120, G_US_LIMITE => 580, G_ESP_BOOT_MS => 30 )
        port map ( clk, sw, btnC, btnU, led, an, seg7, dp,
                   z1_pir, z1_vib, z1_pres, z2_mic, z2_reed, z2_pres,
                   z3_toq, z3_opt, z3_pres, z4_fsr, z4_echo, z4_pres, z4_trig,
                   buzzer, estrobo_en, cerca_en,
                   esp_dados, esp_req, esp_inicio, esp_modo_deg, esp_cmd_ack, esp_cmd_ok,
                   esp_ack, esp_arm_req, esp_disarm_req, esp_rec_req, esp_ext_req, esp_heartbeat, esp_reset );

    -- modelo da ESP32: recebe as mensagens (handshake de 4 fases)
    esp_rx: process
        variable ender : integer := -1;
    begin
        wait until esp_req = '1';
        wait for 100 ns;
        if esp_inicio = '1' then
            ender := to_integer(unsigned(esp_dados));
        elsif ender >= 0 then
            mem(ender) <= esp_dados;
            n_msg <= n_msg + 1;
            ender := -1;
        end if;
        esp_ack <= '1';
        wait until esp_req = '0';
        wait for 100 ns;
        esp_ack <= '0';
    end process;

    -- heartbeat da ESP: inverte a cada 250 "ms"
    esp_hb: process
    begin
        wait for 250 us;
        if hb_on then esp_heartbeat <= not esp_heartbeat; end if;
        if fim then wait; end if;
    end process;

    -- HC-SR04: responde ao TRIG com eco curto (perto) ou longo (longe)
    hc: process
    begin
        wait until z4_trig = '1';
        wait until z4_trig = '0';
        wait for 2 us;
        z4_echo <= '1';
        if perto then wait for 3 us; else wait for 10 us; end if;   -- 300 ou 1000 ciclos
        z4_echo <= '0';
    end process;

    teste: process
        procedure confere(nome : string; cond : boolean) is
        begin
            if cond then report "OK    : " & nome severity note;
            else report "ERRO  : " & nome severity error; erros <= erros + 1; end if;
        end procedure;
        -- comando da ESP: sobe a linha, espera CMD_ACK, devolve CMD_OK
        procedure comando(signal linha : out std_logic; ok : out std_logic) is
        begin
            linha <= '1';
            wait until esp_cmd_ack = '1' for 50 us;
            ok := esp_cmd_ok;
            linha <= '0';
            wait until esp_cmd_ack = '0' for 50 us;
            wait for 1 us;
        end procedure;
        -- comando de 4 bits {EXT, REC, DISARM, ARM}: sobe as linhas juntas (como a ESP faz)
        procedure codigo(c : std_logic_vector(3 downto 0); ok : out std_logic) is
        begin
            esp_ext_req <= c(3); esp_rec_req <= c(2); esp_disarm_req <= c(1); esp_arm_req <= c(0);
            wait until esp_cmd_ack = '1' for 50 us;
            ok := esp_cmd_ok;
            esp_ext_req <= '0'; esp_rec_req <= '0'; esp_disarm_req <= '0'; esp_arm_req <= '0';
            wait until esp_cmd_ack = '0' for 50 us;
            wait for 1 us;
        end procedure;
        -- espera a ESP receber um valor num endereco (ate 'lim')
        procedure espera_msg(e : integer; v : std_logic_vector(3 downto 0); lim : time; ok : out boolean) is
            variable t0 : time;
        begin
            t0 := now;
            while mem(e) /= v and now - t0 < lim loop
                wait for 1 us;
            end loop;
            ok := mem(e) = v;
        end procedure;
        variable ok  : std_logic;
        variable bom : boolean;
    begin
        sw(4 downto 1) <= "1111";            -- 4 zonas habilitadas
        sw(15 downto 13) <= "001";           -- atraso 10 "s"
        btnC <= '1'; wait for 200 ns; btnC <= '0';

        ---------------------------------------------------------- 1. partida
        wait for 300 us;
        confere("partida: as 4 zonas prontas (LD8..LD11)", led(11 downto 8) = "1111");
        espera_msg(0, "0000", 2 ms, bom);
        confere("ESP recebeu central DESARMADO", bom);
        espera_msg(3, "0001", 2 ms, bom);
        confere("ESP recebeu zona 3 em MONITORA", bom);
        espera_msg(9, "0001", 2 ms, bom);
        confere("ESP recebeu atraso = indice 1 (10 s)", bom);

        ---------------------------------------------------------- 2. arme pelo app
        comando(esp_arm_req, ok);
        confere("ARM_REQ aceito (CMD_OK = 1)", ok = '1');
        espera_msg(0, "0001", 100 us, bom);
        confere("central em TEMPO_SAIDA", bom);
        espera_msg(0, "0010", 1 ms, bom);
        wait for 20 us;
        confere("central ARMADO depois do tempo de saida", bom and led(12) = '1');
        wait for 20 us;
        espera_msg(3, "0010", 1 ms, bom);
        confere("zona 3 em VIGIA", bom);

        ---------------------------------------------------------- 3. violacao da zona 3
        z3_toq <= '1'; wait for 50 us; z3_toq <= '0';
        confere("toque na Z3: AL_Z3 (LD2) acende na hora", led(2) = '1');
        espera_msg(0, "0011", 100 us, bom);
        confere("central em ATRASO (bipes no buzzer)", bom);
        wait for 150 us;
        confere("so toque, sem a barreira ate Tcorr: Z3 em AL_DEG (DEG LD6)", led(6) = '1');
        espera_msg(3, "0101", 1 ms, bom);
        confere("ESP recebeu zona 3 = AL_DEG", bom);
        espera_msg(0, "0100", 1 ms, bom);
        confere("atraso venceu: central ALARME", bom);
        wait for 5 us;
        confere("ALARME: buzzer e cerca ligados", buzzer = '1' and cerca_en = '1');
        wait until estrobo_en = '1' for 600 us;
        confere("ALARME: estrobo piscando", estrobo_en = '1');

        ---------------------------------------------------------- 4. desarme e DEG retido
        comando(esp_disarm_req, ok);
        confere("DISARM_REQ aceito", ok = '1');
        espera_msg(0, "0000", 1 ms, bom);
        wait for 10 us;
        confere("central DESARMADO, buzzer desligado", bom and buzzer = '0');
        wait for 50 us;
        confere("Z3: DEG retido, zona nao pronta (LD10 apagado)", led(6) = '1' and led(10) = '0');
        comando(esp_arm_req, ok);
        confere("ARM_REQ recusado com zona nao pronta", ok = '0');
        wait for 1 ms;                       -- o toque fica esticado por 1 "s" (hold)
        comando(esp_rec_req, ok);
        confere("RECONHECE_REQ aceito", ok = '1');
        wait for 20 us;
        confere("reconhecimento: DEG da Z3 apagou e ela ficou pronta", led(6) = '0' and led(10) = '1');

        ---------------------------------------------------------- 5. cabo solto (laco de presenca)
        z2_pres <= '1'; wait for 20 us;
        confere("Z2 com cabo solto: F, DEG (LD5) e nao pronta", led(5) = '1' and led(9) = '0');
        espera_msg(6, "0000", 1 ms, bom);    -- sensores Z2: pronta=0, pres_ok=0
        confere("ESP recebeu Z2 sem presenca", bom);
        comando(esp_arm_req, ok);
        confere("ARM_REQ recusado com cabo solto", ok = '0');
        z2_pres <= '0'; wait for 20 us;
        confere("cabo religado: Z2 pronta de novo", led(9) = '1');

        ---------------------------------------------------------- 6. arme pela chave, atraso 0, ultrassom
        sw(15 downto 13) <= "000";           -- atraso 0
        wait for 1 us;
        sw(0) <= '1';
        wait for 30 us;
        confere("SW0 + atraso 0: armada direto, sem tempo de saida", led(12) = '1');
        wait for 30 us;
        perto <= true;
        wait for 100 us;
        confere("objeto perto do ultrassom: AL_Z4 (LD3)", led(3) = '1');
        wait for 10 us;
        confere("atraso 0: ALARME imediato", led(13) = '1');
        perto <= false;
        sw(0) <= '0';
        wait for 30 us;
        confere("SW0 desceu: desarmou", led(12) = '0' and led(13) = '0');

        ---------------------------------------------------------- 7. ESP travada
        hb_on <= false;
        wait until esp_reset = '0' for 5 ms;
        confere("sem heartbeat: FPGA reinicia a ESP (EN em 0)", esp_reset = '0');
        confere("modo degradado ligado (LD14)", led(14) = '1' and esp_modo_deg = '1');
        hb_on <= true;
        wait until esp_modo_deg = '0' for 5 ms;
        confere("ESP voltou e recebeu varredura: modo degradado desligou", esp_modo_deg = '0');
        espera_msg(10, "0001", 2 ms, bom);
        confere("ESP recebeu contador de resets = 1", bom);

        ---------------------------------------------------------- 8. comandos novos (IA e voz)
        codigo("1100", ok);                  -- ISOLAR zona 1
        confere("ISOLAR zona 1 aceito", ok = '1');
        espera_msg(1, "0000", 1 ms, bom);
        confere("ESP recebeu zona 1 = ISOLADA", bom);
        confere("zona isolada continua pronta (LD8)", led(8) = '1');
        sw(15 downto 13) <= "001";           -- atraso 10 "s"
        comando(esp_arm_req, ok);
        confere("arma com a zona 1 isolada", ok = '1');
        espera_msg(0, "0010", 1 ms, bom);
        wait for 20 us;
        confere("central ARMADO", bom);
        z1_pir <= '1'; z1_vib <= '1'; wait for 50 us; z1_pir <= '0'; z1_vib <= '0';
        wait for 20 us;
        confere("zona 1 isolada: PIR + vibracao nao geram AL (LD0) nem atraso", led(0) = '0' and mem(0) = "0010");
        codigo("0111", ok);                  -- DISPARAR (IA)
        confere("DISPARAR aceito com a central armada", ok = '1');
        wait for 20 us;
        confere("DISPARAR: ALARME na hora, sem atraso (LD13 e buzzer)", led(13) = '1' and buzzer = '1');
        comando(esp_disarm_req, ok);
        espera_msg(0, "0000", 1 ms, bom);
        wait for 10 us;
        confere("desarme depois do DISPARAR", bom and led(13) = '0');
        codigo("0111", ok);                  -- panico por voz com a central desarmada
        confere("DISPARAR (panico) aceito com a central desarmada", ok = '1');
        wait for 20 us;
        confere("panico: ALARME na hora, sem tempo de saida (LD13 e buzzer)", led(13) = '1' and buzzer = '1');
        comando(esp_disarm_req, ok);
        espera_msg(0, "0000", 1 ms, bom);
        wait for 10 us;
        confere("desarme depois do panico", bom and led(13) = '0');
        codigo("0011", ok);
        confere("codigo invalido (ARM + DISARM juntos) recusado", ok = '0');
        codigo("1000", ok);                  -- REATIVAR zona 1
        confere("REATIVAR zona 1 aceito", ok = '1');
        espera_msg(1, "0001", 1 ms, bom);
        confere("ESP recebeu zona 1 = MONITORA de novo", bom);

        report "FIM: " & integer'image(erros) & " erro(s), " & integer'image(n_msg) & " mensagens recebidas pela ESP";
        fim <= true;
        wait;
    end process;
end sim;
