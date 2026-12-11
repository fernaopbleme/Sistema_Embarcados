----------------------------------------------------------------------------------
-- mef_central (G4) - versao 2 da ponte com a nuvem
--
-- Mesmas portas da versao que passou 30/30 na placa: no block design basta
-- trocar o arquivo e clicar em "Refresh Changed Modules". Nenhum fio novo.
--
-- O que mudou (so o lado dos comandos da ESP32, linhas JB2 e JB3):
--   * A FPGA espera as linhas assentarem (~2 ms) e le as duas juntas:
--       JB2 JB3
--        1   0   ARMAR      (aceito se nenhuma zona HABILITADA estiver com DEG;
--                            zona isolada pela chave nao bloqueia mais o arme)
--        0   1   DESARMAR   (qualquer estado; se ja estava desarmada, vale
--                            como RECONHECER: limpa o DEG retido das zonas)
--        1   1   DISPARAR   (panico/IA: vai direto para DISPARO, qualquer estado)
--   * ARMAR com a central ja armada responde OK e nao mexe no estado
--     (antes, voltava de ATRASO/DISPARO para ARMADA).
--   * ACK do barramento de zonas passa por sincronizador.
--   * Comando remoto tem prioridade sobre a MEF no mesmo ciclo.
-- Botoes, chaves, display, varredura das zonas e heartbeat: iguais.
--
-- Visao geral do que este bloco faz (5 partes, na ordem do arquivo):
--   1. Sincroniza os botoes e as linhas da ESP32 (sinais de fora do clock) e
--      tira o repique do BTNC (debounce de 20 ms).
--   2. Recebe os comandos remotos da ESP32 (ARMAR, DESARMAR, DISPARAR,
--      RECONHECER) e responde CMD_ACK (recebi) e CMD_OK (aceitei/recusei).
--   3. MEF da central, com 4 estados:
--        DESARMADA --BTNC/ARMAR--> ARMADA --zona em alarme--> ATRASO --tempo--> DISPARO
--        (atraso 0 s: ARMADA vai direto a DISPARO; DISPARAR remoto: qualquer -> DISPARO)
--        DISPARO fica travado: so sai com BTNC, DESARMAR remoto ou reset (BTNU).
--   4. Roteia as chaves de teste para a zona escolhida e monta o display.
--   5. Fala com a ESP32: supervisao de heartbeat e varredura das 4 zonas
--      pelo barramento DADOS[3:0] + REQ/ACK.
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity mef_central is
    Port ( clk             : in  STD_LOGIC;
           rst             : in  STD_LOGIC;
           tick_ms         : in  STD_LOGIC;
           -- Botoes e chaves da Basys 3
           btn_arm_toggle  : in  STD_LOGIC;                      -- BTNC: arma/desarma local
           btn_ack         : in  STD_LOGIC;                      -- BTNL: reconhece DEG
           zona_sel        : in  STD_LOGIC_VECTOR(1 downto 0);   -- SW5..SW4: zona exibida/testada
           teste_in        : in  STD_LOGIC;                      -- SW6: modo teste
           forca_a_in      : in  STD_LOGIC;                      -- SW7: sensor A simulado
           forca_b_in      : in  STD_LOGIC;                      -- SW8: sensor B simulado
           falha_inj_in    : in  STD_LOGIC;                      -- SW9: injeta falha
           atraso_sel      : in  STD_LOGIC_VECTOR(1 downto 0);   -- 0s, 5s, 15s, 120s (SW12..SW11)
           -- Barramentos vindos das 4 MEFs de zona
           al_z            : in  STD_LOGIC_VECTOR(3 downto 0);   -- AL de cada zona (bit 0 = zona 1)
           deg_z           : in  STD_LOGIC_VECTOR(3 downto 0);   -- DEG de cada zona
           ea_z1           : in  STD_LOGIC_VECTOR(2 downto 0);
           ea_z2           : in  STD_LOGIC_VECTOR(2 downto 0);
           ea_z3           : in  STD_LOGIC_VECTOR(2 downto 0);
           ea_z4           : in  STD_LOGIC_VECTOR(2 downto 0);
           -- Saidas distribuidas para as 4 zonas
           seg_out         : out STD_LOGIC;                      -- central armada (para as zonas e a ESP32)
           ack_out         : out STD_LOGIC;                      -- reconhecer (BTNL ou remoto) para as zonas
           teste_z         : out STD_LOGIC_VECTOR(3 downto 0);
           forca_a_z       : out STD_LOGIC_VECTOR(3 downto 0);
           forca_b_z       : out STD_LOGIC_VECTOR(3 downto 0);
           falha_inj_z     : out STD_LOGIC_VECTOR(3 downto 0);
           -- Atuadores e Display
           sirene          : out STD_LOGIC;                      -- 1 so em DISPARO
           contramedida_1  : out STD_LOGIC;                      -- estrobo (1 so em DISPARO)
           contramedida_2  : out STD_LOGIC;                      -- cerca via rele (1 so em DISPARO)
           disp_armada     : out STD_LOGIC;
           disp_al         : out STD_LOGIC;
           disp_deg        : out STD_LOGIC;
           disp_zona_num   : out STD_LOGIC_VECTOR(3 downto 0);
           disp_ea         : out STD_LOGIC_VECTOR(2 downto 0);
           -- Interface GPIO com ESP32
           esp_arm_req     : in  STD_LOGIC;                      -- JB2: linha ARM
           esp_disarm_req  : in  STD_LOGIC;                      -- JB3: linha DISARM
           esp_heartbeat   : in  STD_LOGIC;                      -- JA7: pulso de vida (nao ligado na ponte atual)
           esp_ack         : in  STD_LOGIC;                      -- JB7: ACK do barramento de zonas
           esp_cmd_ack     : out STD_LOGIC;                      -- JB9: "recebi o comando"
           esp_cmd_ok      : out STD_LOGIC;                      -- JB10: "aceitei" (1) ou "recusei" (0)
           esp_rst_en      : out STD_LOGIC;                      -- JA8: reset da ESP32 (nao ligado ao EN)
           esp_req         : out STD_LOGIC;                      -- JC2: REQ do barramento de zonas
           esp_dados       : out STD_LOGIC_VECTOR(3 downto 0) ); -- JC3..JC8: [3:2] zona, [1] AL, [0] DEG
end mef_central;

architecture Behavioral of mef_central is
    -- Estados da central (tipo enumerado: o Vivado escolhe a codificacao)
    type t_central is (ST_DESARMADA, ST_ARMADA, ST_ATRASO, ST_DISPARO);
    signal st : t_central := ST_DESARMADA;

    -- Botoes e comandos sincronizados
    -- (registradores de deslocamento de 3 bits: bit 2 = valor sincronizado)
    signal b_arm_s, b_ack_s, e_arm_s, e_dis_s, e_ack_s : std_logic_vector(2 downto 0) := "000";
    signal db_arm_cnt : integer range 0 to 2_000_000 := 0;          -- debounce do BTNC: 20 ms
    signal btn_arm_clean, btn_arm_prev : std_logic := '0';          -- BTNC filtrado e seu valor anterior
    signal pulso_arm_local, pulso_ack : std_logic;                  -- pulsos de 1 ciclo ao apertar BTNC / BTNL

    -- Comandos remotos: espera as duas linhas assentarem e decodifica
    type t_cmd is (C_OCIOSO, C_ASSENTA, C_ESPERA);
    signal cmd_st      : t_cmd := C_OCIOSO;                         -- ocioso / assentando / esperando soltar
    signal cnt_assenta : integer range 0 to 3 := 0;                 -- ms esperando as linhas assentarem
    signal cmd_ack_i   : std_logic := '0';
    signal cmd_ok_i    : std_logic := '0';
    signal ack_remoto  : std_logic := '0';                          -- RECONHECER vindo da ESP32
    signal bloqueia    : std_logic;                                 -- 1 = alguma zona habilitada com DEG (recusa arme remoto)
    signal linha_arm, linha_dis : std_logic;                        -- linhas ARM e DISARM ja sincronizadas

    -- Temporizador de atraso (0 a 120.000 ms)
    signal atraso_alvo_ms : unsigned(16 downto 0);                       -- atraso escolhido nas chaves
    signal cnt_atraso_ms  : unsigned(16 downto 0) := (others => '0');    -- ms ja contados em ATRASO

    -- Supervisao de Heartbeat da ESP32
    signal hb_s1, hb_s2, hb_prev : std_logic := '0';
    signal cnt_hb_ms  : integer range 0 to 5_000 := 0;
    signal cnt_rst_ms : integer range 0 to 200   := 0;
    signal esp_rst_i  : std_logic := '1';

    -- Varredura ciclica das 4 zonas para a ESP32 (DADOS + REQ/ACK)
    signal scan_idx   : unsigned(1 downto 0) := "00";
    signal cnt_scan   : integer range 0 to 250 := 0;
    signal req_i      : std_logic := '0';
    signal dados_i    : std_logic_vector(3 downto 0) := "0000";

    signal qualquer_al : std_logic;                                 -- alguma zona em alarme (estados 3, 4 ou 5)
begin
    -- OU dos AL das 4 zonas: basta uma zona em alarme para a central reagir
    qualquer_al <= '1' when al_z /= "0000" else '0';

    -- Zona isolada (ea = "000") tem DEG = 1 por definicao: nao bloqueia o arme remoto
    bloqueia <= '1' when (deg_z(0) = '1' and ea_z1 /= "000") or
                         (deg_z(1) = '1' and ea_z2 /= "000") or
                         (deg_z(2) = '1' and ea_z3 /= "000") or
                         (deg_z(3) = '1' and ea_z4 /= "000") else '0';

    -- Atraso de entrada escolhido pelas chaves SW12..SW11 (em ms)
    with atraso_sel select
        atraso_alvo_ms <= to_unsigned(0,       17) when "00",
                          to_unsigned(5_000,   17) when "01",
                          to_unsigned(15_000,  17) when "10",
                          to_unsigned(120_000, 17) when others;

    -- PARTE 1. Sincronizacao de entradas assincronas e debounce do BTNC
    -- Cada entrada entra num registrador de 3 bits (desloca a cada clock).
    -- O BTNC so muda de valor depois de 20 ms estavel (2_000_000 ciclos).
    process(clk)
    begin
        if rising_edge(clk) then
            b_arm_s <= b_arm_s(1 downto 0) & btn_arm_toggle;
            b_ack_s <= b_ack_s(1 downto 0) & btn_ack;
            e_arm_s <= e_arm_s(1 downto 0) & esp_arm_req;
            e_dis_s <= e_dis_s(1 downto 0) & esp_disarm_req;
            e_ack_s <= e_ack_s(1 downto 0) & esp_ack;

            if b_arm_s(2) /= btn_arm_clean then
                if db_arm_cnt < 2_000_000 then db_arm_cnt <= db_arm_cnt + 1;
                else btn_arm_clean <= b_arm_s(2); db_arm_cnt <= 0; end if;
            else
                db_arm_cnt <= 0;
            end if;
            btn_arm_prev <= btn_arm_clean;
        end if;
    end process;

    linha_arm <= e_arm_s(2);
    linha_dis <= e_dis_s(2);

    -- Detector de borda de subida: um pulso de 1 ciclo a cada aperto do botao
    -- (segurar o botao nao arma e desarma varias vezes)
    pulso_arm_local <= '1' when (btn_arm_clean = '1' and btn_arm_prev = '0') else '0';
    pulso_ack       <= '1' when (b_ack_s(1) = '1' and b_ack_s(2) = '0') else '0';
    -- Reconhecer chega as zonas pelo BTNL ou pela ESP32
    ack_out         <= pulso_ack or ack_remoto;

    esp_cmd_ack <= cmd_ack_i;
    esp_cmd_ok  <= cmd_ok_i;

    -- PARTE 2 e 3. Comandos remotos + MEF central (no mesmo processo, para o
    -- comando remoto ter prioridade sobre os botoes no mesmo ciclo)
    --
    -- Aperto de mao de um comando:
    --   ESP32 sobe ARM e/ou DISARM -> FPGA espera ~2 ms (C_ASSENTA) -> decide,
    --   sobe CMD_ACK e poe CMD_OK -> segura ate a ESP32 soltar as linhas
    --   (C_ESPERA) -> desce CMD_ACK. Pulso menor que o assentamento = ruido.
    process(clk)
    begin
        if rising_edge(clk) then
            ack_remoto <= '0';
            if rst = '1' then
                st <= ST_DESARMADA;
                cnt_atraso_ms <= (others => '0');
                cmd_st <= C_OCIOSO; cnt_assenta <= 0;
                cmd_ack_i <= '0';
                cmd_ok_i  <= '0';
            else
                -- ---------------- comando remoto ----------------
                -- (maquina de 3 estados: C_OCIOSO -> C_ASSENTA -> C_ESPERA)
                case cmd_st is
                    when C_OCIOSO =>
                        cmd_ack_i <= '0';
                        if linha_arm = '1' or linha_dis = '1' then     -- alguma linha subiu
                            cmd_st <= C_ASSENTA; cnt_assenta <= 0;
                        end if;

                    when C_ASSENTA =>
                        -- 2 a 3 ms para a ESP terminar de subir as linhas
                        if linha_arm = '0' and linha_dis = '0' then
                            cmd_st <= C_OCIOSO;                -- ruido: ignora
                        elsif tick_ms = '1' then
                            if cnt_assenta < 2 then
                                cnt_assenta <= cnt_assenta + 1;
                            else
                                cmd_st    <= C_ESPERA;
                                cmd_ack_i <= '1';
                                if linha_arm = '1' and linha_dis = '1' then        -- DISPARAR
                                    cmd_ok_i <= '1';
                                elsif linha_arm = '1' then                         -- ARMAR
                                    -- recusa so se estiver desarmada E com zona em DEG
                                    if st /= ST_DESARMADA or bloqueia = '0' then
                                        cmd_ok_i <= '1';
                                    else
                                        cmd_ok_i <= '0';
                                    end if;
                                else                                               -- DESARMAR
                                    cmd_ok_i <= '1';
                                    if st = ST_DESARMADA then
                                        ack_remoto <= '1';                         -- = RECONHECER
                                    end if;
                                end if;
                            end if;
                        end if;

                    when C_ESPERA =>
                        -- segura CMD_ACK ate a ESP soltar as duas linhas
                        if linha_arm = '0' and linha_dis = '0' then
                            cmd_st    <= C_OCIOSO;
                            cmd_ack_i <= '0';
                        end if;
                end case;

                -- ---------------- MEF central ----------------
                -- Primeiro: o comando remoto decidido NESTE ciclo (mesma condicao
                -- do fim do C_ASSENTA). Senao: a MEF normal, pelos botoes e zonas.
                if cmd_st = C_ASSENTA and tick_ms = '1' and cnt_assenta = 2 and
                   (linha_arm = '1' or linha_dis = '1') then
                    -- o comando remoto decidido neste ciclo tem prioridade
                    cnt_atraso_ms <= (others => '0');
                    if linha_arm = '1' and linha_dis = '1' then          -- DISPARAR: panico ou IA
                        st <= ST_DISPARO;
                    elsif linha_arm = '1' then                           -- ARMAR (ja armada: nao muda)
                        if st = ST_DESARMADA and bloqueia = '0' then
                            st <= ST_ARMADA;
                        end if;
                    else                                                 -- DESARMAR (ou RECONHECER)
                        st <= ST_DESARMADA;
                    end if;
                else
                    case st is
                        -- Desarmada: o BTNC arma (o arme local nao checa DEG:
                        -- quem esta na placa ve o display)
                        when ST_DESARMADA =>
                            cnt_atraso_ms <= (others => '0');
                            if pulso_arm_local = '1' then
                                st <= ST_ARMADA;
                            end if;

                        -- Armada: espera alguma zona entrar em alarme
                        when ST_ARMADA =>
                            cnt_atraso_ms <= (others => '0');
                            if pulso_arm_local = '1' then
                                st <= ST_DESARMADA;
                            elsif qualquer_al = '1' then
                                if atraso_alvo_ms = 0 then
                                    st <= ST_DISPARO;
                                else
                                    st <= ST_ATRASO;
                                end if;
                            end if;

                        -- Atraso de entrada: tempo para o morador desarmar
                        when ST_ATRASO =>
                            if pulso_arm_local = '1' then
                                st <= ST_DESARMADA;
                            elsif cnt_atraso_ms >= atraso_alvo_ms then
                                st <= ST_DISPARO;
                            elsif tick_ms = '1' then
                                cnt_atraso_ms <= cnt_atraso_ms + 1;
                            end if;

                        -- Disparo: travado. Mesmo que a zona volte ao normal,
                        -- a sirene so desliga com desarme
                        when ST_DISPARO =>
                            if pulso_arm_local = '1' then
                                st <= ST_DESARMADA;
                            end if;
                    end case;
                end if;
            end if;
        end if;
    end process;

    -- Saidas da MEF central
    seg_out        <= '0' when st = ST_DESARMADA else '1';      -- ARMADA, ATRASO e DISPARO contam como armada
    sirene         <= '1' when st = ST_DISPARO   else '0';
    contramedida_1 <= '1' when st = ST_DISPARO   else '0';
    contramedida_2 <= '1' when st = ST_DISPARO   else '0';

    -- PARTE 4. Roteamento de TESTE e falha injetada apenas para a zona selecionada
    -- (logica combinacional: as outras zonas recebem 0)
    process(zona_sel, teste_in, forca_a_in, forca_b_in, falha_inj_in)
    begin
        teste_z     <= (others => '0');
        forca_a_z   <= (others => '0');
        forca_b_z   <= (others => '0');
        falha_inj_z <= (others => '0');
        case zona_sel is
            when "00" => teste_z(0) <= teste_in; forca_a_z(0) <= forca_a_in; forca_b_z(0) <= forca_b_in; falha_inj_z(0) <= falha_inj_in;
            when "01" => teste_z(1) <= teste_in; forca_a_z(1) <= forca_a_in; forca_b_z(1) <= forca_b_in; falha_inj_z(1) <= falha_inj_in;
            when "10" => teste_z(2) <= teste_in; forca_a_z(2) <= forca_a_in; forca_b_z(2) <= forca_b_in; falha_inj_z(2) <= falha_inj_in;
            when others => teste_z(3) <= teste_in; forca_a_z(3) <= forca_a_in; forca_b_z(3) <= forca_b_in; falha_inj_z(3) <= falha_inj_in;
        end case;
    end process;

    -- Display de 7 segmentos conforme zona_sel: mostra a central e a zona escolhida
    disp_armada <= '0' when st = ST_DESARMADA else '1';
    disp_al     <= '1' when st = ST_DISPARO   else al_z(to_integer(unsigned(zona_sel)));
    disp_deg    <= deg_z(to_integer(unsigned(zona_sel)));

    with zona_sel select
        disp_zona_num <= "0001" when "00",
                         "0010" when "01",
                         "0011" when "10",
                         "0100" when others;

    with zona_sel select
        disp_ea <= ea_z1 when "00",
                   ea_z2 when "01",
                   ea_z3 when "10",
                   ea_z4 when others;

    -- PARTE 5a. Supervisao de Heartbeat da ESP32 + pulso de reset em EN (igual a versao 1)
    -- Se o pino de heartbeat ficar 5 s sem mudar, baixa esp_rst_en por 150 ms.
    -- Na montagem final esse pino NAO vai ao EN da ESP32: a ponte atual nao manda
    -- heartbeat e seria reiniciada a cada 5 s.
    process(clk)
    begin
        if rising_edge(clk) then
            if rst = '1' then
                hb_s1 <= '0'; hb_s2 <= '0'; hb_prev <= '0';
                cnt_hb_ms <= 0; cnt_rst_ms <= 0; esp_rst_i <= '1';
            else
                hb_s1 <= esp_heartbeat;
                hb_s2 <= hb_s1;
                hb_prev <= hb_s2;

                if esp_rst_i = '0' then
                    if tick_ms = '1' then
                        if cnt_rst_ms < 150 then cnt_rst_ms <= cnt_rst_ms + 1;
                        else esp_rst_i <= '1'; cnt_rst_ms <= 0; cnt_hb_ms <= 0; end if;
                    end if;
                elsif hb_s2 /= hb_prev then
                    cnt_hb_ms <= 0;
                elsif tick_ms = '1' then
                    if cnt_hb_ms < 5_000 then
                        cnt_hb_ms <= cnt_hb_ms + 1;
                    else
                        esp_rst_i  <= '0';
                        cnt_rst_ms <= 0;
                    end if;
                end if;
            end if;
        end if;
    end process;
    esp_rst_en <= esp_rst_i;

    -- PARTE 5b. Protocolo DADOS[3:0] + REQ/ACK: [3:2]=ID zona, [1]=AL, [0]=DEG (igual a versao 1)
    -- A cada 200 ms poe uma zona nos fios de dados e sobe REQ. Espera o ACK da
    -- ESP32 (sincronizado), desce REQ e passa para a proxima zona (scan_idx).
    -- Sem ACK, fica esperando na mesma zona (por isso o fio do JB7 e essencial).
    process(clk)
    begin
        if rising_edge(clk) then
            if rst = '1' then
                scan_idx <= "00"; cnt_scan <= 0; req_i <= '0'; dados_i <= "0000";
            elsif req_i = '0' then                         -- intervalo entre zonas: conta 200 ms
                if tick_ms = '1' then
                    if cnt_scan < 200 then
                        cnt_scan <= cnt_scan + 1;
                    else
                        cnt_scan <= 0;
                        dados_i  <= std_logic_vector(scan_idx) & al_z(to_integer(scan_idx)) & deg_z(to_integer(scan_idx));
                        req_i    <= '1';
                    end if;
                end if;
            else                                           -- REQ alto: espera o ACK
                if e_ack_s(2) = '1' then
                    req_i    <= '0';
                    scan_idx <= scan_idx + 1;
                end if;
            end if;
        end if;
    end process;
    esp_req   <= req_i;
    esp_dados <= dados_i;
end Behavioral;
