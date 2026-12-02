----------------------------------------------------------------------------------
-- Projeto Final de Sistemas Embarcados - Grupo G4
-- Modulo:      zona2
-- Autores:     sensores e tempos: Rafael Ohara (fpga/equipe/zona2_rafael)
--              estrutura (condiciona_sensor + mef_zona): Leonardo (zona1/zona3)
-- G4 (integracao, Fernao): a Zona 2 passa a usar a mesma mef_zona das outras
--   zonas (exigencia do enunciado: mesma MEF, AL na 1a evidencia, Tcorr).
--   Do trabalho do Rafael ficaram os tempos e polaridades dos sensores:
--     microfone KY-038 (A): sem filtro, pulso esticado por 500 ms
--     reed MC-38 (B): debounce de 20 ms, '1' = porta aberta (pull-up no XDC,
--                     fio solto tambem le '1' = aberto)
--   e entram o laco de presenca (pres) e a saida pronta, como nas outras.
-- Tcorr (tcorr_sel): "00" = 100 ms, "01" = 1 s, "10" = 3 s, "11" = 5 s.
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity zona2 is
    Generic ( G_FILTRO_PRES : natural := 2_000_000;  -- 20 ms no laco de presenca
              G_DIAG_MS     : natural := 3_000;      -- estabilizacao dos sensores
              G_FILTRO_MIC  : natural := 0;          -- Rafael: microfone sem filtro
              G_FILTRO_REED : natural := 2_000_000;  -- Rafael: 20 ms
              G_HOLD_MIC_MS : natural := 500;        -- Rafael: estica o pulso por 500 ms
              G_HOLD_REED_MS: natural := 0;          -- porta aberta ja e um nivel
              G_TRAV_MIC_MS : natural := 30_000;     -- microfone em '1' por 30 s = travado
              G_TRAV_REED_MS: natural := 0;          -- porta aberta muito tempo nao e falha
              G_INVERTE_MIC : boolean := false;
              G_INVERTE_REED: boolean := false );
    Port ( clk, rst, tick_ms : in STD_LOGIC;
           mic        : in  STD_LOGIC;   -- DO do KY-038
           reed       : in  STD_LOGIC;   -- reed MC-38 (1 = aberto)
           pres       : in  STD_LOGIC;   -- laco de presenca (0 = cabo ligado)
           seg        : in  STD_LOGIC;   -- central armada
           en_z2      : in  STD_LOGIC;
           teste      : in  STD_LOGIC;
           forca_mic  : in  STD_LOGIC;
           forca_reed : in  STD_LOGIC;
           falha_inj  : in  STD_LOGIC;
           ack        : in  STD_LOGIC;
           tcorr_sel  : in  STD_LOGIC_VECTOR(1 downto 0);
           al_z2, deg_z2, armada_z2, diag_ok, f_z2 : out STD_LOGIC;
           mic_q, reed_q : out STD_LOGIC;
           pronta, pres_ok : out STD_LOGIC;
           ea_z2      : out STD_LOGIC_VECTOR(2 downto 0) );
end zona2;

architecture Behavioral of zona2 is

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

    signal mic_qi, reed_qi     : std_logic;
    signal mic_trav, reed_trav : std_logic;
    signal sa, sb, f          : std_logic;
    signal mic_in, reed_in      : std_logic;
    signal pres_ab            : std_logic;   -- G4: laco aberto (filtrado)
    signal al_i, deg_i, diag_i : std_logic;  -- G4: copias internas para calcular pronta
    signal ea_i               : std_logic_vector(2 downto 0);
    signal tcorr              : std_logic_vector(13 downto 0);
begin

mic_in  <= mic;
reed_in <= reed;

cond_mic: condiciona_sensor
    generic map ( G_FILTRO_CICLOS => G_FILTRO_MIC, G_HOLD_MS => G_HOLD_MIC_MS,
                  G_TRAVADO_MS => G_TRAV_MIC_MS, G_INVERTE => G_INVERTE_MIC )
    port map ( clk => clk, rst => rst, tick_ms => tick_ms, entrada => mic_in,
               sinc => open, filtrado => open, qualificado => mic_qi, travado => mic_trav );

cond_reed: condiciona_sensor
    generic map ( G_FILTRO_CICLOS => G_FILTRO_REED, G_HOLD_MS => G_HOLD_REED_MS,
                  G_TRAVADO_MS => G_TRAV_REED_MS, G_INVERTE => G_INVERTE_REED )
    port map ( clk => clk, rst => rst, tick_ms => tick_ms, entrada => reed_in,
               sinc => open, filtrado => open, qualificado => reed_qi, travado => reed_trav );

-- G4: laco de presenca. O pino 7 do RJ45 vai ao GND no comodo e tem pull-up
-- na central: cabo ligado le 0; cabo solto ou cortado le 1 -> falha F.
cond_pres: condiciona_sensor
    generic map ( G_FILTRO_CICLOS => G_FILTRO_PRES, G_HOLD_MS => 0,
                  G_TRAVADO_MS => 0, G_INVERTE => false )
    port map ( clk => clk, rst => rst, tick_ms => tick_ms, entrada => pres,
               sinc => open, filtrado => pres_ab, qualificado => open, travado => open );
pres_ok <= not pres_ab;

-- modo TESTE: os estimulos substituem os sensores (injecao de falhas)
sa <= forca_mic when teste = '1' else mic_qi;
sb <= forca_reed when teste = '1' else reed_qi;

-- falha diagnosticada: injetada pela chave, sensor travado em 1 ou laco aberto
f <= falha_inj or mic_trav or reed_trav or pres_ab;   -- G4: + laco aberto

with tcorr_sel select
    tcorr <= std_logic_vector(to_unsigned(100,  14)) when "00",
             std_logic_vector(to_unsigned(1000, 14)) when "01",
             std_logic_vector(to_unsigned(3000, 14)) when "10",
             std_logic_vector(to_unsigned(5000, 14)) when others;

mef: mef_zona
    generic map ( G_DIAG_MS => G_DIAG_MS )
    port map ( clk => clk, rst => rst, tick_ms => tick_ms,
               en => en_z2, seg => seg, sa => sa, sb => sb, f => f, ack => ack,
               tcorr_ms => tcorr,
               al => al_i, deg => deg_i, armada => armada_z2,          -- G4: via sinais internos
               diag_ok => diag_i, eao => ea_i );

al_z2   <= al_i;
deg_z2  <= deg_i;
diag_ok <= diag_i;
ea_z2   <= ea_i;

-- G4: pronta = zona isolada (nao impede o arme) ou em MONITORA com diagnostico
-- concluido, sensores em repouso e sem DEG (DEG em MONITORA = F ou DEG retido).
pronta <= '1' when en_z2 = '0' else
          '1' when ea_i = "001" and diag_i = '1' and sa = '0' and sb = '0' and deg_i = '0' else
          '0';

mic_q <= sa;
reed_q <= sb;
f_z2  <= f;

end Behavioral;