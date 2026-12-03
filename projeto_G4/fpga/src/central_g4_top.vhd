----------------------------------------------------------------------------------
-- Projeto Final de Sistemas Embarcados - Grupo G4
-- Modulo:      central_g4_top   (Set as Top)   autor: Fernao, com Claude
-- Placa:       Basys 3 (xc7a35tcpg236-1), clk de 100 MHz no pino W5
--
-- Liga todos os blocos (veja o block design em docs/fpga_integracao.md):
--   zona1..zona4 (Leonardo / Rafael)  -> AL, DEG, pronta de cada zona
--   unidade_controle + temporizador (professor, adaptados) -> arme, atraso, alarme
--   saidas -> buzzer, estrobo, cerca
--   display_alarme -> 7 segmentos
--   interface_esp + supervisor_esp -> ESP32
--
-- Chaves:  SW0 armar            SW1..SW4 habilita Z1..Z4
--          SW5 modo TESTE       SW6 forca sensor A    SW7 forca sensor B
--          SW9..SW8 zona alvo do teste/falha (00 = Z1 ... 11 = Z4)
--          SW10 falha injetada na zona alvo
--          SW12..SW11 Tcorr (00 = 100 ms, 01 = 1 s, 10 = 3 s, 11 = 5 s)
--          SW15..SW13 atraso (000 = 0 s, 001 = 10, 010 = 20, 011 = 30,
--                             100 = 45, 101 = 60, 110 = 90, 111 = 120 s)
-- Botoes:  btnC reset           btnU reconhecer DEG retido
-- LEDs:    LD0..LD3 AL Z1..Z4   LD4..LD7 DEG Z1..Z4   LD8..LD11 pronta Z1..Z4
--          LD12 armada  LD13 alarme  LD14 ESP em falha (modo degradado)
--          LD15 estrobo
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity central_g4_top is
    Generic ( -- valores reais da placa; o testbench usa valores menores
              G_TICK_DIV   : positive := 100_000;      -- 1 ms
              G_CICLOS_SEG : integer  := 100_000_000;  -- 1 s do temporizador
              G_DIAG_Z1    : natural  := 30_000;       -- aquecimento do PIR
              G_DIAG       : natural  := 3_000;        -- demais zonas
              G_FILTRO     : natural  := 2_000_000;    -- 20 ms (botao, PIR, toque, reed, FSR, laco)
              G_FILTRO_RAP : natural  := 100_000;      -- 1 ms (barreira optica)
              G_FILTRO_VIB : natural  := 10_000;       -- 100 us (SW-420, pulsos curtos)
              G_US_CICLO   : integer  := 6_000_000;    -- ultrassom: 60 ms
              G_US_PULSO   : integer  := 1_000;
              G_US_MIN     : integer  := 12_000;
              G_US_LIMITE  : integer  := 58_000;
              G_ESP_BOOT_MS: natural  := 10_000 );
    Port ( clk  : in  STD_LOGIC;
           sw   : in  STD_LOGIC_VECTOR(15 downto 0);
           btnC : in  STD_LOGIC;
           btnU : in  STD_LOGIC;
           led  : out STD_LOGIC_VECTOR(15 downto 0);
           an   : out STD_LOGIC_VECTOR(3 downto 0);
           seg7 : out STD_LOGIC_VECTOR(6 downto 0);
           dp   : out STD_LOGIC;
           -- sensores (Pmod JA e JB)
           z1_pir, z1_vib, z1_pres   : in STD_LOGIC;
           z2_mic, z2_reed, z2_pres  : in STD_LOGIC;
           z3_toq, z3_opt, z3_pres   : in STD_LOGIC;
           z4_fsr, z4_echo, z4_pres  : in STD_LOGIC;
           z4_trig                   : out STD_LOGIC;
           -- atuadores (Pmod JB)
           buzzer, estrobo_en, cerca_en : out STD_LOGIC;
           -- ESP32 (Pmod JC e JXADC)
           esp_dados      : out STD_LOGIC_VECTOR(3 downto 0);
           esp_req, esp_inicio, esp_modo_deg, esp_cmd_ack, esp_cmd_ok : out STD_LOGIC;
           esp_ack, esp_arm_req, esp_disarm_req, esp_rec_req, esp_ext_req, esp_heartbeat : in STD_LOGIC;
           esp_reset      : out STD_LOGIC );   -- so puxa para 0 (senao alta impedancia)
end central_g4_top;

architecture Structural of central_g4_top is
    signal r1, r2, rst   : std_logic := '1';
    signal tick          : std_logic;
    signal sw_a, sw_s    : std_logic_vector(15 downto 0) := (others => '0');
    attribute ASYNC_REG : string;
    attribute ASYNC_REG of sw_a, sw_s : signal is "TRUE";
    signal btnU_f, btnU_ant, ack_btn, ack_app, ack_all : std_logic := '0';

    -- teste por zona
    signal alvo                  : std_logic_vector(4 downto 1);
    signal tst, fa, fb, finj     : std_logic_vector(4 downto 1);

    -- zonas
    signal al, deg, pronta, pres_ok, f, sa, sb : std_logic_vector(4 downto 1);
    signal ea1, ea2, ea3, ea4 : std_logic_vector(2 downto 0);
    signal prontas           : std_logic;

    -- central
    signal seg_cmd, dtemp, stemp, sem_atraso : std_logic;
    signal armada_uc, alarme_uc, esp32_uc    : std_logic;
    signal eao_uc                            : std_logic_vector(3 downto 0);
    signal arm_a, arm_s, alm_a, alm_s        : std_logic := '0';
    signal eao_a, eao_s                      : std_logic_vector(3 downto 0) := (others => '0');
    attribute ASYNC_REG of arm_a, alm_a, eao_a : signal is "TRUE";
    signal central_cod                       : std_logic_vector(2 downto 0);
    signal desarmada, atraso                 : std_logic;

    -- ESP
    signal var_ok, esp_rst_i, modo_deg : std_logic;
    signal wdt                         : std_logic_vector(3 downto 0);
    signal saida_estrobo               : std_logic;
    -- (VHDL-93 nao aceita expressoes no port map: montadas aqui)
    signal disparo                     : std_logic;
    signal iso, en_z                   : std_logic_vector(4 downto 1);   -- zonas isoladas pelo app
    signal dispara_ia                  : std_logic;
    signal zonas_val, sens_val         : std_logic_vector(15 downto 0);
begin

---------------------------------------------------------------- reset, base de tempo, chaves
process(clk)
begin
    if rising_edge(clk) then
        r1 <= btnC; r2 <= r1; rst <= r2;
        sw_a <= sw; sw_s <= sw_a;
    end if;
end process;

base_tempo: entity work.tick_1ms
    generic map ( G_DIVISOR => G_TICK_DIV )
    port map ( clk => clk, rst => rst, tick => tick );

-- btnU: debounce (condiciona_sensor do Leonardo) e pulso de 1 ciclo
deb_btnU: entity work.condiciona_sensor
    generic map ( G_FILTRO_CICLOS => G_FILTRO, G_HOLD_MS => 0, G_TRAVADO_MS => 0, G_INVERTE => false )
    port map ( clk => clk, rst => rst, tick_ms => tick, entrada => btnU,
               sinc => open, filtrado => btnU_f, qualificado => open, travado => open );
process(clk)
begin
    if rising_edge(clk) then
        btnU_ant <= btnU_f;
        ack_btn  <= btnU_f and not btnU_ant;
    end if;
end process;
ack_all <= ack_btn or ack_app;

-- modo TESTE e falha injetada valem so para a zona escolhida em SW9..SW8
with sw_s(9 downto 8) select
    alvo <= "0001" when "00", "0010" when "01", "0100" when "10", "1000" when others;
tst  <= alvo when sw_s(5)  = '1' else "0000";
finj <= alvo when sw_s(10) = '1' else "0000";
fa   <= (others => sw_s(6));
fb   <= (others => sw_s(7));

---------------------------------------------------------------- zonas
z1: entity work.zona1
    generic map ( G_FILTRO_PRES => G_FILTRO, G_DIAG_MS => G_DIAG_Z1,
                  G_FILTRO_PIR => G_FILTRO, G_FILTRO_VIB => G_FILTRO_VIB )
    port map ( clk => clk, rst => rst, tick_ms => tick, pir => z1_pir, vib => z1_vib, pres => z1_pres,
               seg => arm_s, en_z1 => en_z(1), teste => tst(1), forca_pir => fa(1), forca_vib => fb(1),
               falha_inj => finj(1), ack => ack_all, tcorr_sel => sw_s(12 downto 11),
               al_z1 => al(1), deg_z1 => deg(1), armada_z1 => open, diag_ok => open, f_z1 => f(1),
               pir_sinc => open, vib_sinc => open, pir_q => sa(1), vib_q => sb(1),
               pronta => pronta(1), pres_ok => pres_ok(1), ea_z1 => ea1 );

z2: entity work.zona2
    generic map ( G_FILTRO_PRES => G_FILTRO, G_DIAG_MS => G_DIAG, G_FILTRO_REED => G_FILTRO )
    port map ( clk => clk, rst => rst, tick_ms => tick, mic => z2_mic, reed => z2_reed, pres => z2_pres,
               seg => arm_s, en_z2 => en_z(2), teste => tst(2), forca_mic => fa(2), forca_reed => fb(2),
               falha_inj => finj(2), ack => ack_all, tcorr_sel => sw_s(12 downto 11),
               al_z2 => al(2), deg_z2 => deg(2), armada_z2 => open, diag_ok => open, f_z2 => f(2),
               mic_q => sa(2), reed_q => sb(2), pronta => pronta(2), pres_ok => pres_ok(2), ea_z2 => ea2 );

z3: entity work.zona3
    generic map ( G_FILTRO_PRES => G_FILTRO, G_DIAG_MS => G_DIAG,
                  G_FILTRO_TOQ => G_FILTRO, G_FILTRO_OPT => G_FILTRO_RAP )
    port map ( clk => clk, rst => rst, tick_ms => tick, toq => z3_toq, opt => z3_opt, pres => z3_pres,
               seg => arm_s, en_z3 => en_z(3), teste => tst(3), forca_toq => fa(3), forca_opt => fb(3),
               falha_inj => finj(3), ack => ack_all, tcorr_sel => sw_s(12 downto 11),
               al_z3 => al(3), deg_z3 => deg(3), armada_z3 => open, diag_ok => open, f_z3 => f(3),
               toq_sinc => open, opt_sinc => open, toq_q => sa(3), opt_q => sb(3),
               pronta => pronta(3), pres_ok => pres_ok(3), ea_z3 => ea3 );

z4: entity work.zona4
    generic map ( G_FILTRO_PRES => G_FILTRO, G_DIAG_MS => G_DIAG, G_FILTRO_FSR => G_FILTRO,
                  G_US_CICLO => G_US_CICLO, G_US_PULSO => G_US_PULSO,
                  G_US_MIN => G_US_MIN, G_US_LIMITE => G_US_LIMITE )
    port map ( clk => clk, rst => rst, tick_ms => tick, fsr => z4_fsr, hc_echo => z4_echo,
               hc_trig => z4_trig, pres => z4_pres,
               seg => arm_s, en_z4 => en_z(4), teste => tst(4), forca_fsr => fa(4), forca_us => fb(4),
               falha_inj => finj(4), ack => ack_all, tcorr_sel => sw_s(12 downto 11),
               al_z4 => al(4), deg_z4 => deg(4), armada_z4 => open, diag_ok => open, f_z4 => f(4),
               fsr_q => sa(4), us_q => sb(4), pronta => pronta(4), pres_ok => pres_ok(4), ea_z4 => ea4 );

prontas <= pronta(1) and pronta(2) and pronta(3) and pronta(4);

-- a zona vigia com a chave ligada E sem isolamento pelo app (comando ISOLAR)
en_z <= sw_s(4 downto 1) and not iso;

---------------------------------------------------------------- central (professor, adaptada)
uc: entity work.unidade_controle
    port map ( clk => clk, stemp => stemp, dtemp => dtemp,
               z1 => al(1), z2 => al(2), z3 => al(3), z4 => al(4),
               pronta1 => pronta(1), pronta2 => pronta(2), pronta3 => pronta(3), pronta4 => pronta(4),
               sem_atraso => sem_atraso, dispara => dispara_ia, armada => armada_uc, alarme => alarme_uc,
               esp32 => esp32_uc, eao => eao_uc, seg => seg_cmd );

temp: entity work.temporizador
    generic map ( G_CICLOS_SEG => G_CICLOS_SEG )
    port map ( clk => clk, dtemp => dtemp, seg => seg_cmd, stemp => stemp,
               sem_atraso => sem_atraso, ajuste => sw_s(15 downto 13) );

-- a unidade_controle roda nos clocks do atrasador: sincroniza as saidas
process(clk)
begin
    if rising_edge(clk) then
        arm_a <= armada_uc; arm_s <= arm_a;
        alm_a <= alarme_uc; alm_s <= alm_a;
        eao_a <= eao_uc;    eao_s <= eao_a;
    end if;
end process;

-- estado da central para o protocolo: 0 DESARMADO, 1 TEMPO_SAIDA, 2 ARMADO, 3 ATRASO, 4 ALARME
with eao_s select
    central_cod <= "000" when "0000",
                   "001" when "0001" | "0010" | "0011",
                   "010" when "0100",
                   "011" when "0101" | "0110" | "0111",
                   "100" when others;
desarmada <= '1' when eao_s = "0000" else '0';
atraso    <= '1' when central_cod = "011" else '0';

---------------------------------------------------------------- saidas e display
sai: entity work.saidas
    port map ( clk => clk, rst => rst, tick_ms => tick, alarme => alm_s, atraso => atraso,
               buzzer => buzzer, estrobo_en => saida_estrobo, cerca_en => cerca_en );
estrobo_en <= saida_estrobo;

disp: entity work.display_alarme
    port map ( clk => clk, rst => rst, tick_ms => tick, armada => arm_s,
               disparo => disparo, teste => sw_s(5), en => en_z,
               al => al, deg => deg, ea_z1 => ea1, ea_z2 => ea2, ea_z3 => ea3, ea_z4 => ea4,
               an => an, seg7 => seg7, dp => dp );

---------------------------------------------------------------- ESP32
-- nibbles do protocolo: zona = {F, estado}; sensores = {pronta, cabo ok, B, A}
disparo   <= alm_s or atraso;
zonas_val <= f(4) & ea4 & f(3) & ea3 & f(2) & ea2 & f(1) & ea1;
sens_val  <= pronta(4) & pres_ok(4) & sb(4) & sa(4) & pronta(3) & pres_ok(3) & sb(3) & sa(3) &
             pronta(2) & pres_ok(2) & sb(2) & sa(2) & pronta(1) & pres_ok(1) & sb(1) & sa(1);

esp_if: entity work.interface_esp
    port map ( clk => clk, rst => rst, tick_ms => tick,
               central_cod => central_cod,
               zonas_val => zonas_val, sens_val => sens_val,
               atraso_idx => sw_s(15 downto 13), wdt_cont => wdt,
               sw_armar => sw_s(0), prontas => prontas, desarmada => desarmada,
               seg_out => seg_cmd, iso_out => iso, dispara_out => dispara_ia,
               ack_out => ack_app, varredura_ok => var_ok,
               esp_dados => esp_dados, esp_req => esp_req, esp_inicio => esp_inicio,
               esp_ack => esp_ack, esp_cmd_ack => esp_cmd_ack, esp_cmd_ok => esp_cmd_ok,
               esp_arm_req => esp_arm_req, esp_disarm_req => esp_disarm_req, esp_rec_req => esp_rec_req,
               esp_ext_req => esp_ext_req );

sup: entity work.supervisor_esp
    generic map ( G_BOOT_MS => G_ESP_BOOT_MS )
    port map ( clk => clk, rst => rst, tick_ms => tick, heartbeat => esp_heartbeat,
               varredura_ok => var_ok, esp_reset => esp_rst_i,
               modo_degradado => modo_deg, resets => wdt );

esp_modo_deg <= modo_deg;
esp_reset    <= '0' when esp_rst_i = '1' else 'Z';   -- nunca forca 3,3 V no EN da ESP

---------------------------------------------------------------- LEDs
led(3 downto 0)   <= al;
led(7 downto 4)   <= deg;
led(11 downto 8)  <= pronta;
led(12)           <= arm_s;
led(13)           <= alm_s;
led(14)           <= modo_deg;
led(15)           <= saida_estrobo;

end Structural;
