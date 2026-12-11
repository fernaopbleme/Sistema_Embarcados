----------------------------------------------------------------------------------
-- Projeto Final de Sistemas Embarcados - Grupo G4
-- Modulo:      zona3 (comodo sudoeste)
-- Sensores:    A = toque capacitivo TTP223 (atras da porta), pino JXADC7
--              B = barreira optica: laser KY-008 + modulo LDR, pino JXADC8
--
-- Mesma estrutura da zona1: um condiciona_sensor por sensor + uma mef_zona.
--
-- Polaridade do laser: o modulo LDR usado da 0 V com o laser chegando e ~3,3 V
-- com o feixe cortado (escuro). O valor que vale e o do top_g4.vhd:
-- G_INVERTE_OPT => false. O padrao "true" abaixo so e usado se a zona3 for
-- instanciada sem esse parametro (receptor que da 0 com o feixe cortado).
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity zona3 is
    Generic ( G_DIAG_MS        : natural := 3_000;      -- 3 s de diagnostico
              G_FILTRO_TOQ     : natural := 2_000_000;  -- 20 ms
              G_FILTRO_OPT     : natural := 100_000;    -- 1 ms (corte rapido do feixe)
              G_HOLD_TOQ_MS    : natural := 1_000;      -- estica o toque por 1 s
              G_HOLD_OPT_MS    : natural := 1_000;      -- estica o corte do feixe por 1 s
              G_TRAV_TOQ_MS    : natural := 30_000;     -- toque ativo por 30 s = falha
              G_TRAV_OPT_MS    : natural := 10_000;     -- feixe cortado por 10 s = falha (desalinhado)
              G_INVERTE_TOQ    : boolean := false;
              G_INVERTE_OPT    : boolean := true );     -- receptor 0 = feixe cortado/desconectado
    Port ( clk       : in  STD_LOGIC;
           rst       : in  STD_LOGIC;
           tick_ms   : in  STD_LOGIC;
           toq       : in  STD_LOGIC;                      -- sensor A (JXADC7)
           opt       : in  STD_LOGIC;                      -- sensor B (JXADC8)
           seg       : in  STD_LOGIC;                      -- central armada
           en_z3     : in  STD_LOGIC;                      -- chave SW2
           teste     : in  STD_LOGIC;
           forca_a   : in  STD_LOGIC;                      -- SW7 no modo teste
           forca_b   : in  STD_LOGIC;                      -- SW8 no modo teste
           falha_inj : in  STD_LOGIC;                      -- SW9
           ack       : in  STD_LOGIC;
           tcorr_sel : in  STD_LOGIC;                      -- SW10
           al_z3     : out STD_LOGIC;
           deg_z3    : out STD_LOGIC;
           ea_z3     : out STD_LOGIC_VECTOR(2 downto 0) );
end zona3;

architecture Behavioral of zona3 is
    component condiciona_sensor is
        Generic ( G_FILTRO_CICLOS, G_HOLD_MS, G_TRAVADO_MS : natural; G_INVERTE : boolean );
        Port ( clk, rst, tick_ms, entrada : in STD_LOGIC;
               sinc, filtrado, qualificado, travado : out STD_LOGIC );
    end component;

    component mef_zona is
        Generic ( G_DIAG_MS : natural );
        Port ( clk, rst, tick_ms, en, seg, sa, sb, f, ack : in STD_LOGIC;
               tcorr_ms : in STD_LOGIC_VECTOR(13 downto 0);
               al, deg, armada, diag_ok : out STD_LOGIC;
               eao : out STD_LOGIC_VECTOR(2 downto 0) );
    end component;

    signal toq_qi, opt_qi, toq_trav, opt_trav, sa, sb, f : std_logic;
    signal tcorr : std_logic_vector(13 downto 0);
begin
    -- Condicionamento do toque (sensor A)
    cond_toq: condiciona_sensor
        generic map ( G_FILTRO_TOQ, G_HOLD_TOQ_MS, G_TRAV_TOQ_MS, G_INVERTE_TOQ )
        port map ( clk, rst, tick_ms, toq, open, open, toq_qi, toq_trav );

    -- Condicionamento da barreira optica (sensor B)
    cond_opt: condiciona_sensor
        generic map ( G_FILTRO_OPT, G_HOLD_OPT_MS, G_TRAV_OPT_MS, G_INVERTE_OPT )
        port map ( clk, rst, tick_ms, opt, open, open, opt_qi, opt_trav );

    -- Modo teste: chaves no lugar dos sensores
    sa <= forca_a when teste = '1' else toq_qi;
    sb <= forca_b when teste = '1' else opt_qi;
    -- Falha: injetada ou sensor travado
    f  <= falha_inj or toq_trav or opt_trav;

    -- Tcorr pela SW10: 3 s ou 100 ms
    tcorr <= std_logic_vector(to_unsigned(3000, 14)) when tcorr_sel = '1' else
             std_logic_vector(to_unsigned(100,  14));

    mef: mef_zona
        generic map ( G_DIAG_MS => G_DIAG_MS )
        port map ( clk, rst, tick_ms, en_z3, seg, sa, sb, f, ack, tcorr,
                   al_z3, deg_z3, open, open, ea_z3 );
end Behavioral;
