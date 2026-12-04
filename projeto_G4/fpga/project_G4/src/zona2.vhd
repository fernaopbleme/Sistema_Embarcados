library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity zona2 is
    Generic ( G_DIAG_MS        : natural := 2_000;
              G_FILTRO_MIC     : natural := 10_000;     -- 100 us
              G_FILTRO_REED    : natural := 2_000_000;  -- 20 ms
              G_HOLD_MIC_MS    : natural := 500;
              G_HOLD_REED_MS   : natural := 500;
              G_TRAV_MIC_MS    : natural := 10_000;
              G_TRAV_REED_MS   : natural := 30_000;
              G_INVERTE_MIC    : boolean := false;
              G_INVERTE_REED   : boolean := false );
    Port ( clk       : in  STD_LOGIC;
           rst       : in  STD_LOGIC;
           tick_ms   : in  STD_LOGIC;
           mic       : in  STD_LOGIC;
           reed      : in  STD_LOGIC;
           seg       : in  STD_LOGIC;
           en_z2     : in  STD_LOGIC;
           teste     : in  STD_LOGIC;
           forca_a   : in  STD_LOGIC;
           forca_b   : in  STD_LOGIC;
           falha_inj : in  STD_LOGIC;
           ack       : in  STD_LOGIC;
           tcorr_sel : in  STD_LOGIC;
           al_z2     : out STD_LOGIC;
           deg_z2    : out STD_LOGIC;
           ea_z2     : out STD_LOGIC_VECTOR(2 downto 0) );
end zona2;

architecture Behavioral of zona2 is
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

    signal mic_qi, reed_qi, mic_trav, reed_trav, sa, sb, f : std_logic;
    signal tcorr : std_logic_vector(13 downto 0);
begin
    cond_mic: condiciona_sensor
        generic map ( G_FILTRO_MIC, G_HOLD_MIC_MS, G_TRAV_MIC_MS, G_INVERTE_MIC )
        port map ( clk, rst, tick_ms, mic, open, open, mic_qi, mic_trav );

    cond_reed: condiciona_sensor
        generic map ( G_FILTRO_REED, G_HOLD_REED_MS, G_TRAV_REED_MS, G_INVERTE_REED )
        port map ( clk, rst, tick_ms, reed, open, open, reed_qi, reed_trav );

    sa <= forca_a when teste = '1' else mic_qi;
    sb <= forca_b when teste = '1' else reed_qi;
    f  <= falha_inj or mic_trav or reed_trav;

    tcorr <= std_logic_vector(to_unsigned(3000, 14)) when tcorr_sel = '1' else
             std_logic_vector(to_unsigned(100,  14));

    mef: mef_zona
        generic map ( G_DIAG_MS => G_DIAG_MS )
        port map ( clk, rst, tick_ms, en_z2, seg, sa, sb, f, ack, tcorr,
                   al_z2, deg_z2, open, open, ea_z2 );
end Behavioral;