----------------------------------------------------------------------------------
-- Projeto Final de Sistemas Embarcados - Grupo G4
-- Modulo:      zona4
-- Autores:     sensores e tempos: Rafael Ohara (fpga/equipe/zona4_rafael)
--              estrutura (condiciona_sensor + mef_zona): Leonardo (zona1/zona3)
-- G4 (integracao, Fernao): mesma mef_zona das outras zonas. Do trabalho do
--   Rafael ficaram o driver do HC-SR04 (bloco ultrassom) e o debounce de
--   20 ms do FSR402. Entram o laco de presenca (pres) e a saida pronta.
--     FSR402 + comparador LM393 (A): '1' = pisou. Se o LED do modulo acender
--       com o DO em 0, ponha G_INVERTE_FSR = true.
--     HC-SR04 (B): objeto entre ~2 e ~10 cm (2 leituras seguidas).
-- Tcorr (tcorr_sel): "00" = 100 ms, "01" = 1 s, "10" = 3 s, "11" = 5 s.
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity zona4 is
    Generic ( G_FILTRO_PRES : natural := 2_000_000;
              G_DIAG_MS     : natural := 3_000;
              G_FILTRO_FSR  : natural := 2_000_000;  -- Rafael: 20 ms
              G_HOLD_FSR_MS : natural := 1_000;
              G_HOLD_US_MS  : natural := 1_000;
              G_TRAV_FSR_MS : natural := 60_000;     -- pisado 60 s = travado
              G_TRAV_US_MS  : natural := 60_000;     -- objeto parado na frente 60 s = travado
              G_INVERTE_FSR : boolean := false;
              -- tempos do ultrassom (padrao = Rafael, 100 MHz)
              G_US_CICLO    : integer := 6_000_000;
              G_US_PULSO    : integer := 1_000;
              G_US_MIN      : integer := 12_000;
              G_US_LIMITE   : integer := 58_000 );
    Port ( clk, rst, tick_ms : in STD_LOGIC;
           fsr        : in  STD_LOGIC;   -- DO do comparador do FSR402
           hc_echo    : in  STD_LOGIC;   -- ECHO (com divisor 1k/2k)
           hc_trig    : out STD_LOGIC;
           pres       : in  STD_LOGIC;
           seg        : in  STD_LOGIC;
           en_z4      : in  STD_LOGIC;
           teste      : in  STD_LOGIC;
           forca_fsr  : in  STD_LOGIC;
           forca_us   : in  STD_LOGIC;
           falha_inj  : in  STD_LOGIC;
           ack        : in  STD_LOGIC;
           tcorr_sel  : in  STD_LOGIC_VECTOR(1 downto 0);
           al_z4, deg_z4, armada_z4, diag_ok, f_z4 : out STD_LOGIC;
           fsr_q, us_q : out STD_LOGIC;
           pronta, pres_ok : out STD_LOGIC;
           ea_z4      : out STD_LOGIC_VECTOR(2 downto 0) );
end zona4;

architecture Behavioral of zona4 is

component condiciona_sensor is
    Generic ( G_FILTRO_CICLOS : natural;
              G_HOLD_MS       : natural;
              G_TRAVADO_MS    : natural;
              G_INVERTE       : boolean );
    Port ( clk, rst, tick_ms, entrada : in STD_LOGIC;
           sinc, filtrado, qualificado, travado : out STD_LOGIC );
end component;

component mef_zona is
    Generic ( G_DIAG_MS : natural );
    Port ( clk, rst, tick_ms, en, seg, sa, sb, f, ack : in STD_LOGIC;
           tcorr_ms : in  STD_LOGIC_VECTOR(13 downto 0);
           al, deg, armada, diag_ok : out STD_LOGIC;
           eao      : out STD_LOGIC_VECTOR(2 downto 0) );
end component;

    signal fsr_qi, us_qi     : std_logic;
    signal fsr_trav, us_trav : std_logic;
    signal sa, sb, f          : std_logic;
    signal fsr_in, us_in      : std_logic;
    signal pres_ab            : std_logic;   -- G4: laco aberto (filtrado)
    signal al_i, deg_i, diag_i : std_logic;  -- G4: copias internas para calcular pronta
    signal ea_i               : std_logic_vector(2 downto 0);
    signal tcorr              : std_logic_vector(13 downto 0);
begin

fsr_in <= fsr;

cond_fsr: condiciona_sensor
    generic map ( G_FILTRO_CICLOS => G_FILTRO_FSR, G_HOLD_MS => G_HOLD_FSR_MS,
                  G_TRAVADO_MS => G_TRAV_FSR_MS, G_INVERTE => G_INVERTE_FSR )
    port map ( clk => clk, rst => rst, tick_ms => tick_ms, entrada => fsr_in,
               sinc => open, filtrado => open, qualificado => fsr_qi, travado => fsr_trav );

cond_us: condiciona_sensor
    generic map ( G_FILTRO_CICLOS => 0, G_HOLD_MS => G_HOLD_US_MS,
                  G_TRAVADO_MS => G_TRAV_US_MS, G_INVERTE => false )
    port map ( clk => clk, rst => rst, tick_ms => tick_ms, entrada => us_in,
               sinc => open, filtrado => open, qualificado => us_qi, travado => us_trav );

-- Rafael: driver do HC-SR04
us_drv: entity work.ultrassom
    generic map ( G_CICLO => G_US_CICLO, G_PULSO => G_US_PULSO,
                  G_MIN_ECHO => G_US_MIN, G_LIMITE_ECHO => G_US_LIMITE )
    port map ( clk => clk, rst => rst, hc_echo => hc_echo, hc_trig => hc_trig, perto => us_in );

-- G4: laco de presenca. O pino 7 do RJ45 vai ao GND no comodo e tem pull-up
-- na central: cabo ligado le 0; cabo solto ou cortado le 1 -> falha F.
cond_pres: condiciona_sensor
    generic map ( G_FILTRO_CICLOS => G_FILTRO_PRES, G_HOLD_MS => 0,
                  G_TRAVADO_MS => 0, G_INVERTE => false )
    port map ( clk => clk, rst => rst, tick_ms => tick_ms, entrada => pres,
               sinc => open, filtrado => pres_ab, qualificado => open, travado => open );
pres_ok <= not pres_ab;

-- modo TESTE: os estimulos substituem os sensores (injecao de falhas)
sa <= forca_fsr when teste = '1' else fsr_qi;
sb <= forca_us when teste = '1' else us_qi;

-- falha diagnosticada: injetada pela chave, sensor travado em 1 ou laco aberto
f <= falha_inj or fsr_trav or us_trav or pres_ab;   -- G4: + laco aberto

with tcorr_sel select
    tcorr <= std_logic_vector(to_unsigned(100,  14)) when "00",
             std_logic_vector(to_unsigned(1000, 14)) when "01",
             std_logic_vector(to_unsigned(3000, 14)) when "10",
             std_logic_vector(to_unsigned(5000, 14)) when others;

mef: mef_zona
    generic map ( G_DIAG_MS => G_DIAG_MS )
    port map ( clk => clk, rst => rst, tick_ms => tick_ms,
               en => en_z4, seg => seg, sa => sa, sb => sb, f => f, ack => ack,
               tcorr_ms => tcorr,
               al => al_i, deg => deg_i, armada => armada_z4,          -- G4: via sinais internos
               diag_ok => diag_i, eao => ea_i );

al_z4   <= al_i;
deg_z4  <= deg_i;
diag_ok <= diag_i;
ea_z4   <= ea_i;

-- G4: pronta = zona isolada (nao impede o arme) ou em MONITORA com diagnostico
-- concluido, sensores em repouso e sem DEG (DEG em MONITORA = F ou DEG retido).
pronta <= '1' when en_z4 = '0' else
          '1' when ea_i = "001" and diag_i = '1' and sa = '0' and sb = '0' and deg_i = '0' else
          '0';

fsr_q <= sa;
us_q <= sb;
f_z4  <= f;

end Behavioral;