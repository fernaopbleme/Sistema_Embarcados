----------------------------------------------------------------------------------
-- Projeto Final de Sistemas Embarcados - Grupo G4
-- Modulo:      zona1
-- Autor:       Leonardo (original em fpga/equipe/zona1_leonardo)
-- G4 (integracao, Fernao): mudancas marcadas com "-- G4:"
--   1) entrada pres: laco de presenca do RJ45 (aberto = cabo solto) entra na falha F
--   2) saida pronta: zona em repouso, usada pela unidade_controle para aceitar o arme
-- Descricao:   Zona 1 completa: condicionamento do HC-SR501 (PIR) e do
--              SW-420 (vibracao), modo TESTE, composicao da falha F,
--              selecao de Tcorr e a MEF da zona.
-- Tcorr (tcorr_sel): "00" = 100 ms, "01" = 1 s, "10" = 3 s, "11" = 5 s.
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity zona1 is
    Generic ( G_FILTRO_PRES   : natural := 2_000_000;  -- G4: 20 ms no laco de presenca
              G_DIAG_MS        : natural := 30_000;     -- aquecimento do PIR
              G_FILTRO_PIR     : natural := 2_000_000;  -- 20 ms
              G_FILTRO_VIB     : natural := 10_000;     -- 100 us
              G_HOLD_VIB_MS    : natural := 1_000;      -- estica pulsos do SW-420 por 1 s
              G_TRAV_PIR_MS    : natural := 60_000;     -- PIR em '1' por 60 s = travado
              G_TRAV_VIB_MS    : natural := 10_000;     -- SW-420 em '1' por 10 s = travado
              G_INVERTE_VIB    : boolean := false );    -- true se o SW-420 for ativo em 0
    Port ( clk        : in  STD_LOGIC;
           rst        : in  STD_LOGIC;
           tick_ms    : in  STD_LOGIC;
           pir        : in  STD_LOGIC;                     -- JA7: OUT do HC-SR501
           vib        : in  STD_LOGIC;                     -- JA8: DO do SW-420
           pres       : in  STD_LOGIC;                     -- G4: laco de presenca (0 = cabo ligado)
           seg        : in  STD_LOGIC;                     -- arme da central
           en_z1      : in  STD_LOGIC;                     -- 1 = zona habilitada
           teste      : in  STD_LOGIC;                     -- 1 = modo TESTE
           forca_pir  : in  STD_LOGIC;                     -- estimulo A no modo TESTE
           forca_vib  : in  STD_LOGIC;                     -- estimulo B no modo TESTE
           falha_inj  : in  STD_LOGIC;                     -- falha injetada (F)
           ack        : in  STD_LOGIC;                     -- pulso de reconhecimento
           tcorr_sel  : in  STD_LOGIC_VECTOR(1 downto 0);
           al_z1      : out STD_LOGIC;
           deg_z1     : out STD_LOGIC;
           armada_z1  : out STD_LOGIC;
           diag_ok    : out STD_LOGIC;
           f_z1       : out STD_LOGIC;
           pir_sinc   : out STD_LOGIC;
           vib_sinc   : out STD_LOGIC;
           pir_q      : out STD_LOGIC;
           vib_q      : out STD_LOGIC;
           pronta     : out STD_LOGIC;                     -- G4: pode armar
           pres_ok    : out STD_LOGIC;                     -- G4: cabo da zona ligado
           ea_z1      : out STD_LOGIC_VECTOR(2 downto 0) );
end zona1;

architecture Behavioral of zona1 is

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

    signal pir_qi, vib_qi     : std_logic;
    signal pir_trav, vib_trav : std_logic;
    signal sa, sb, f          : std_logic;
    signal pres_ab            : std_logic;   -- G4: laco aberto (filtrado)
    signal al_i, deg_i, diag_i : std_logic;  -- G4: copias internas para calcular pronta
    signal ea_i               : std_logic_vector(2 downto 0);
    signal tcorr              : std_logic_vector(13 downto 0);
begin

cond_pir: condiciona_sensor
    generic map ( G_FILTRO_CICLOS => G_FILTRO_PIR,
                  G_HOLD_MS       => 0,
                  G_TRAVADO_MS    => G_TRAV_PIR_MS,
                  G_INVERTE       => false )
    port map ( clk => clk, rst => rst, tick_ms => tick_ms, entrada => pir,
               sinc => pir_sinc, filtrado => open,
               qualificado => pir_qi, travado => pir_trav );

cond_vib: condiciona_sensor
    generic map ( G_FILTRO_CICLOS => G_FILTRO_VIB,
                  G_HOLD_MS       => G_HOLD_VIB_MS,
                  G_TRAVADO_MS    => G_TRAV_VIB_MS,
                  G_INVERTE       => G_INVERTE_VIB )
    port map ( clk => clk, rst => rst, tick_ms => tick_ms, entrada => vib,
               sinc => vib_sinc, filtrado => open,
               qualificado => vib_qi, travado => vib_trav );

-- G4: laco de presenca. O pino 7 do RJ45 vai ao GND no comodo e tem pull-up
-- na central: cabo ligado le 0; cabo solto ou cortado le 1 -> falha F.
cond_pres: condiciona_sensor
    generic map ( G_FILTRO_CICLOS => G_FILTRO_PRES, G_HOLD_MS => 0,
                  G_TRAVADO_MS => 0, G_INVERTE => false )
    port map ( clk => clk, rst => rst, tick_ms => tick_ms, entrada => pres,
               sinc => open, filtrado => pres_ab, qualificado => open, travado => open );
pres_ok <= not pres_ab;

-- modo TESTE: os estimulos substituem os sensores
sa <= forca_pir when teste = '1' else pir_qi;
sb <= forca_vib when teste = '1' else vib_qi;

-- falha: injetada pela chave ou sensor travado em '1'
f <= falha_inj or pir_trav or vib_trav or pres_ab;   -- G4: + laco aberto

with tcorr_sel select
    tcorr <= std_logic_vector(to_unsigned(100,  14)) when "00",
             std_logic_vector(to_unsigned(1000, 14)) when "01",
             std_logic_vector(to_unsigned(3000, 14)) when "10",
             std_logic_vector(to_unsigned(5000, 14)) when others;

mef: mef_zona
    generic map ( G_DIAG_MS => G_DIAG_MS )
    port map ( clk => clk, rst => rst, tick_ms => tick_ms,
               en => en_z1, seg => seg, sa => sa, sb => sb, f => f, ack => ack,
               tcorr_ms => tcorr,
               al => al_i, deg => deg_i, armada => armada_z1,          -- G4: via sinais internos
               diag_ok => diag_i, eao => ea_i );

al_z1   <= al_i;
deg_z1  <= deg_i;
diag_ok <= diag_i;
ea_z1   <= ea_i;

-- G4: pronta = zona isolada (nao impede o arme) ou em MONITORA com diagnostico
-- concluido, sensores em repouso e sem DEG (DEG em MONITORA = F ou DEG retido).
pronta <= '1' when en_z1 = '0' else
          '1' when ea_i = "001" and diag_i = '1' and sa = '0' and sb = '0' and deg_i = '0' else
          '0';

pir_q <= sa;
vib_q <= sb;
f_z1  <= f;

end Behavioral;