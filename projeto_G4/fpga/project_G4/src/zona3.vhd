library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity zona3 is
    Generic ( G_DIAG_MS        : natural := 3_000;
              G_FILTRO_TOQ     : natural := 2_000_000;  -- 20 ms
              G_FILTRO_OPT     : natural := 100_000;    -- 1 ms
              G_HOLD_TOQ_MS    : natural := 1_000;
              G_HOLD_OPT_MS    : natural := 1_000;
              G_TRAV_TOQ_MS    : natural := 30_000;
              G_TRAV_OPT_MS    : natural := 10_000;
              G_INVERTE_TOQ    : boolean := false;
              G_INVERTE_OPT    : boolean := true );     -- receptor 0 = feixe cortado/desconectado
    Port ( clk       : in  STD_LOGIC;
           rst       : in  STD_LOGIC;
           tick_ms   : in  STD_LOGIC;
           toq       : in  STD_LOGIC;
           opt       : in  STD_LOGIC;
           seg       : in  STD_LOGIC;
           en_z3     : in  STD_LOGIC;
           teste     : in  STD_LOGIC;
           forca_a   : in  STD_LOGIC;
           forca_b   : in  STD_LOGIC;
           falha_inj : in  STD_LOGIC;
           ack       : in  STD_LOGIC;
           tcorr_sel : in  STD_LOGIC;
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
    cond_toq: condiciona_sensor
        generic map ( G_FILTRO_TOQ, G_HOLD_TOQ_MS, G_TRAV_TOQ_MS, G_INVERTE_TOQ )
        port map ( clk, rst, tick_ms, toq, open, open, toq_qi, toq_trav );

    cond_opt: condiciona_sensor
        generic map ( G_FILTRO_OPT, G_HOLD_OPT_MS, G_TRAV_OPT_MS, G_INVERTE_OPT )
        port map ( clk, rst, tick_ms, opt, open, open, opt_qi, opt_trav );

    sa <= forca_a when teste = '1' else toq_qi;
    sb <= forca_b when teste = '1' else opt_qi;
    f  <= falha_inj or toq_trav or opt_trav;

    tcorr <= std_logic_vector(to_unsigned(3000, 14)) when tcorr_sel = '1' else
             std_logic_vector(to_unsigned(100,  14));

    mef: mef_zona
        generic map ( G_DIAG_MS => G_DIAG_MS )
        port map ( clk, rst, tick_ms, en_z3, seg, sa, sb, f, ack, tcorr,
                   al_z3, deg_z3, open, open, ea_z3 );
end Behavioral;