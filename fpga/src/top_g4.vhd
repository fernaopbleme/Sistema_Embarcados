----------------------------------------------------------------------------------
-- top_g4 - Projeto Final de Sistemas Embarcados, Grupo G4 (Basys 3, xc7a35tcpg236-1)
--
-- O mesmo circuito do block design design_1 usado na apresentacao (guardado na tag
-- apresentacao-2026-12-10), escrito em VHDL para o projeto sair inteiro de um
-- script (vivado/criar_projeto_g4.tcl), sem importar blocos. Os nomes das portas sao os do design_1_wrapper: o pinos_g4.xdc serve.
--
--   tick_1ms -> zona1..zona4 -> mef_central -> Display
--   al_z/deg_z: bit 0 = zona 1 ... bit 3 = zona 4 (como o Concat do block design)
--   esp_armada = seg_out, esp_disparo = sirene
--   esp_modo_deg = OU dos DEG das 4 zonas
--
-- A mais que o block design: sincronizador de 2 flip-flops nas chaves e no reset.
-- G_SIMULACAO = true encurta os tempos das zonas (so para o testbench).
--
-- Este e o arquivo "de cima" (top level): nao tem logica propria, so liga os
-- blocos entre si e aos pinos da placa (os pinos estao em constraints/pinos_g4.xdc).
--
--   chaves/botoes --> [sincronizador] --+
--                                       v
--   sensores --> zona1 | zona2 | zona3 | zona4 --AL,DEG--> mef_central --> Display
--                 ^ tick_1ms (1 ms)            ^              |  |  |
--                 +--- seg (armada), ack ------+              |  |  +--> LEDs, sirene, estrobo, rele da cerca
--                                                             |  +-----> ESP32 (barramento e comandos)
--                                                             +--------> chaves de teste para a zona escolhida
--
-- Para mudar a polaridade de um sensor, troque o G_INVERTE_* da zona aqui
-- embaixo e gere o bitstream de novo.
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity top_g4 is
    Generic ( G_TICK_DIV  : positive := 100_000;      -- 100 MHz / 100_000 = 1 ms
              G_SIMULACAO : boolean  := false );            -- true so no testbench (tempos curtos)
    Port ( sys_clock      : in  STD_LOGIC;                      -- clock de 100 MHz (pino W5)
           -- chaves
           en_zonas       : in  STD_LOGIC_VECTOR(3 downto 0);   -- SW0..SW3
           zona_sel       : in  STD_LOGIC_VECTOR(1 downto 0);   -- SW5..SW4
           teste_in       : in  STD_LOGIC;                      -- SW6
           forca_a_in     : in  STD_LOGIC;                      -- SW7
           forca_b_in     : in  STD_LOGIC;                      -- SW8
           falha_inj_in   : in  STD_LOGIC;                      -- SW9
           tcorr_sel      : in  STD_LOGIC;                      -- SW10: 0 = 100 ms, 1 = 3 s
           atraso_sel     : in  STD_LOGIC_VECTOR(1 downto 0);   -- SW12..SW11: 0, 5, 15, 120 s
           -- botoes
           btn_arm_toggle : in  STD_LOGIC;                      -- BTNC
           rst            : in  STD_LOGIC;                      -- BTNU
           btn_ack        : in  STD_LOGIC;                      -- BTNL
           -- LEDs e atuadores
           led_al         : out STD_LOGIC_VECTOR(3 downto 0);   -- LD0..LD3
           led_deg        : out STD_LOGIC_VECTOR(3 downto 0);   -- LD4..LD7
           sirene         : out STD_LOGIC;                      -- LD8
           contramedida_1 : out STD_LOGIC;                      -- LD9
           contramedida_2 : out STD_LOGIC;                      -- LD10
           -- display
           seg7           : out STD_LOGIC_VECTOR(6 downto 0);
           dp             : out STD_LOGIC;
           an             : out STD_LOGIC_VECTOR(3 downto 0);
           -- sensores: um Pmod por zona
           pir, vib       : in  STD_LOGIC;                      -- zona 1: JA1, JA2
           mic, reed      : in  STD_LOGIC;                      -- zona 2: JC1, JC10
           toq, opt       : in  STD_LOGIC;                      -- zona 3: JXADC7, JXADC8
           forca, hc_echo : in  STD_LOGIC;                      -- zona 4: JB4, JB8 (ECHO pelo divisor)
           hc_trig        : out STD_LOGIC;                      -- zona 4: JB1 (TRIG do ultrassonico)
           -- ESP32 (Pmods JB, JC e alguns pinos do JA e JXADC)
           esp_arm_req    : in  STD_LOGIC;                      -- JB2  <- GPIO16 (ARM)
           esp_disarm_req : in  STD_LOGIC;                      -- JB3  <- GPIO17 (DISARM)
           esp_heartbeat  : in  STD_LOGIC;                      -- JA7  (nao usado pela ponte atual)
           esp_ack        : in  STD_LOGIC;                      -- JB7  <- GPIO23 (ACK do barramento)
           esp_modo_deg   : out STD_LOGIC;                      -- JA9  -> GPIO5  (DEG geral)
           esp_cmd_ack    : out STD_LOGIC;                      -- JB9  -> GPIO36 (recebi o comando)
           esp_cmd_ok     : out STD_LOGIC;                      -- JB10 -> GPIO15 (aceitei/recusei)
           esp_rst_en     : out STD_LOGIC;                      -- JA8  (nao ligado ao EN)
           esp_req        : out STD_LOGIC;                      -- JC2  -> GPIO4  (REQ do barramento)
           esp_dados      : out STD_LOGIC_VECTOR(3 downto 0);   -- JC3, JC4, JC7, JC8 -> GPIO18, 19, 21, 22
           esp_armada     : out STD_LOGIC;                      -- JC9  -> GPIO13 (central armada)
           esp_disparo    : out STD_LOGIC;                      -- JXADC4 -> GPIO14 (disparo)
           -- atuadores de verdade (Pmod JXADC), todos ativos em 1: 3,3 V no disparo, 0 V no resto.
           -- O lado de 12 V fica no circuito de potencia; a Basys so manda o sinal.
           sirene_en      : out STD_LOGIC;                      -- JXADC1 (J3) = LD8
           rele_cerca     : out STD_LOGIC;                      -- JXADC2 (L3) = LD10: base do NPN do rele (cerca, LED e buzzer)
           estrobo_en     : out STD_LOGIC );                    -- JXADC3 (M2) = LD9
end top_g4;

architecture Behavioral of top_g4 is
    -- tempos das zonas: os do block design ou, na simulacao, curtos
    function t(real_v, sim_v : natural) return natural is
    begin
        if G_SIMULACAO then return sim_v; else return real_v; end if;
    end function;

    signal clk : std_logic;
    -- Sincronizadores: rst_a -> rst_b -> rst_s (reset) e sw_a -> sw_b (13 chaves).
    -- O reset comeca em '1' para o circuito ligar ja resetado.
    signal rst_a, rst_b, rst_s : std_logic := '1';
    signal sw_a, sw_b : std_logic_vector(12 downto 0) := (others => '0');
    attribute ASYNC_REG : string;
    attribute ASYNC_REG of sw_a : signal is "TRUE";
    attribute ASYNC_REG of sw_b : signal is "TRUE";
    attribute ASYNC_REG of rst_a : signal is "TRUE";
    attribute ASYNC_REG of rst_b : signal is "TRUE";

    -- Chaves ja sincronizadas (sufixo _s)
    signal en_s       : std_logic_vector(3 downto 0);
    signal zsel_s     : std_logic_vector(1 downto 0);
    signal atraso_s   : std_logic_vector(1 downto 0);
    signal teste_s, fa_s, fb_s, fi_s, tcorr_s : std_logic;

    -- Fios internos entre os blocos
    signal tick, seg, ack, sir, cm1, cm2 : std_logic;                    -- 1 ms, armada, reconhecer, sirene, contramedidas
    signal al_z, deg_z, teste_z, fa_z, fb_z, fi_z : std_logic_vector(3 downto 0);  -- um bit por zona (bit 0 = zona 1)
    signal ea1, ea2, ea3, ea4, d_ea : std_logic_vector(2 downto 0);      -- estado de cada zona; d_ea = o exibido
    signal d_arm, d_al, d_deg : std_logic;                               -- o que vai para o display
    signal d_zn : std_logic_vector(3 downto 0);                          -- numero da zona exibida
begin
    clk <= sys_clock;

    -- chaves e reset passam por 2 flip-flops (entradas assincronas)
    process(clk)
    begin
        if rising_edge(clk) then
            sw_a  <= atraso_sel & tcorr_sel & falha_inj_in & forca_b_in & forca_a_in & teste_in & zona_sel & en_zonas;
            sw_b  <= sw_a;
            rst_a <= rst;
            rst_b <= rst_a;
            rst_s <= rst_b;
        end if;
    end process;
    -- Separa o vetor sincronizado de volta em cada chave
    en_s     <= sw_b(3 downto 0);
    zsel_s   <= sw_b(5 downto 4);
    teste_s  <= sw_b(6);
    fa_s     <= sw_b(7);
    fb_s     <= sw_b(8);
    fi_s     <= sw_b(9);
    tcorr_s  <= sw_b(10);
    atraso_s <= sw_b(12 downto 11);

    -- Base de tempo de 1 ms para todos os blocos
    base_tempo: entity work.tick_1ms
        generic map ( G_DIVISOR => G_TICK_DIV )
        port map ( clk => clk, rst => rst_s, tick => tick );

    -- As 4 zonas. t(real, simulacao): o primeiro valor vale na placa, o segundo
    -- so no testbench. Filtros em ciclos de 10 ns; HOLD, TRAV e DIAG em ms.

    -- Zona 1 (noroeste): PIR + vibracao. 30 s de diagnostico para o PIR aquecer.
    z1: entity work.zona1
        generic map ( G_DIAG_MS     => t(30_000, 5),
                      G_FILTRO_PIR  => t(2_000_000, 10),
                      G_FILTRO_VIB  => t(10_000, 10),
                      G_HOLD_VIB_MS => t(1_000, 2),
                      G_TRAV_PIR_MS => 60_000,
                      G_TRAV_VIB_MS => 10_000,
                      G_INVERTE_VIB => false )
        port map ( clk => clk, rst => rst_s, tick_ms => tick, pir => pir, vib => vib,
                   seg => seg, en_z1 => en_s(0), teste => teste_z(0), forca_a => fa_z(0),
                   forca_b => fb_z(0), falha_inj => fi_z(0), ack => ack, tcorr_sel => tcorr_s,
                   al_z1 => al_z(0), deg_z1 => deg_z(0), ea_z1 => ea1 );

    -- Zona 2 (nordeste): microfone + reed
    z2: entity work.zona2
        generic map ( G_DIAG_MS      => t(2_000, 5),
                      G_FILTRO_MIC   => t(10_000, 10),
                      G_FILTRO_REED  => t(2_000_000, 10),
                      G_HOLD_MIC_MS  => t(500, 2),
                      G_HOLD_REED_MS => t(500, 2),
                      G_TRAV_MIC_MS  => 10_000,
                      G_TRAV_REED_MS => 30_000,
                      G_INVERTE_MIC  => false,
                      G_INVERTE_REED => false )
        port map ( clk => clk, rst => rst_s, tick_ms => tick, mic => mic, reed => reed,
                   seg => seg, en_z2 => en_s(1), teste => teste_z(1), forca_a => fa_z(1),
                   forca_b => fb_z(1), falha_inj => fi_z(1), ack => ack, tcorr_sel => tcorr_s,
                   al_z2 => al_z(1), deg_z2 => deg_z(1), ea_z2 => ea2 );

    -- Zona 3 (sudoeste): toque + barreira optica
    z3: entity work.zona3
        generic map ( G_DIAG_MS     => t(3_000, 5),
                      G_FILTRO_TOQ  => t(2_000_000, 10),
                      G_FILTRO_OPT  => t(100_000, 10),
                      G_HOLD_TOQ_MS => t(1_000, 2),
                      G_HOLD_OPT_MS => t(1_000, 2),
                      G_TRAV_TOQ_MS => 30_000,
                      G_TRAV_OPT_MS => 10_000,
                      G_INVERTE_TOQ => false,
                      G_INVERTE_OPT => false )              -- modulo LDR: 0 V com o laser, 1 com o feixe cortado
        port map ( clk => clk, rst => rst_s, tick_ms => tick, toq => toq, opt => opt,
                   seg => seg, en_z3 => en_s(2), teste => teste_z(2), forca_a => fa_z(2),
                   forca_b => fb_z(2), falha_inj => fi_z(2), ack => ack, tcorr_sel => tcorr_s,
                   al_z3 => al_z(2), deg_z3 => deg_z(2), ea_z3 => ea3 );

    -- Zona 4 (sudeste): forca + ultrassonico (o HC-SR04 e medido dentro da zona4)
    z4: entity work.zona4
        generic map ( G_DIAG_MS      => t(2_000, 5),
                      G_FILTRO_FORCA => t(2_000_000, 10),
                      G_HOLD_FORCA   => t(1_000, 2),
                      G_TRAV_FORCA   => 30_000,
                      G_INVERTE_F    => true )              -- modulo de forca: D0 3,1 V solto, 0,9 V apertado
        port map ( clk => clk, rst => rst_s, tick_ms => tick, forca => forca, hc_echo => hc_echo,
                   hc_trig => hc_trig, seg => seg, en_z4 => en_s(3), teste => teste_z(3),
                   forca_a => fa_z(3), forca_b => fb_z(3), falha_inj => fi_z(3), ack => ack,
                   tcorr_sel => tcorr_s, al_z4 => al_z(3), deg_z4 => deg_z(3), ea_z4 => ea4 );

    -- Central: junta as 4 zonas, decide o disparo e fala com a ESP32
    central: entity work.mef_central
        port map ( clk => clk, rst => rst_s, tick_ms => tick,
                   btn_arm_toggle => btn_arm_toggle, btn_ack => btn_ack, zona_sel => zsel_s,
                   teste_in => teste_s, forca_a_in => fa_s, forca_b_in => fb_s,
                   falha_inj_in => fi_s, atraso_sel => atraso_s,
                   al_z => al_z, deg_z => deg_z, ea_z1 => ea1, ea_z2 => ea2, ea_z3 => ea3, ea_z4 => ea4,
                   seg_out => seg, ack_out => ack, teste_z => teste_z, forca_a_z => fa_z,
                   forca_b_z => fb_z, falha_inj_z => fi_z,
                   sirene => sir, contramedida_1 => cm1, contramedida_2 => cm2,
                   disp_armada => d_arm, disp_al => d_al, disp_deg => d_deg,
                   disp_zona_num => d_zn, disp_ea => d_ea,
                   esp_arm_req => esp_arm_req, esp_disarm_req => esp_disarm_req,
                   esp_heartbeat => esp_heartbeat, esp_ack => esp_ack,
                   esp_cmd_ack => esp_cmd_ack, esp_cmd_ok => esp_cmd_ok, esp_rst_en => esp_rst_en,
                   esp_req => esp_req, esp_dados => esp_dados );

    -- Display de 7 segmentos
    display: entity work.Display
        port map ( clk => clk, armada => d_arm, al => d_al, deg => d_deg, teste => teste_s,
                   zona_num => d_zn, ea => d_ea, an => an, seg7 => seg7, dp => dp );

    -- LEDs da placa: alarme e DEG de cada zona, sirene e contramedidas
    led_al       <= al_z;
    led_deg      <= deg_z;
    sirene       <= sir;
    contramedida_1 <= cm1;
    contramedida_2 <= cm2;
    -- Cerca: JXADC2 -> 1k -> base de um NPN (2N2222) que puxa o IN do modulo de rele para 0 V.
    -- Com 1 o rele liga os 12 V da protoboard do 555 (cerca pulsando, LED e buzzer); com 0, e com a
    -- FPGA ainda sem programa (10k da base para o GND), o rele fica solto. Os tres sao 1 no DISPARO.
    sirene_en    <= sir;
    rele_cerca   <= cm2;
    estrobo_en   <= cm1;
    -- Fios diretos para a ESP32
    esp_armada   <= seg;
    esp_disparo  <= sir;
    esp_modo_deg <= deg_z(0) or deg_z(1) or deg_z(2) or deg_z(3);   -- alguma zona com DEG
end Behavioral;
