----------------------------------------------------------------------------------
-- condiciona_sensor: sincronizador 2FF, inversao opcional, debounce,
-- estiramento (persistencia) e detector de sensor travado em '1'.
-- G_TRAVADO_MS = 0 desliga o detector.
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity condiciona_sensor is
    Generic ( G_FILTRO_CICLOS : natural := 2_000_000;  -- 20 ms a 100 MHz
              G_HOLD_MS       : natural := 0;          -- 0 = sem estiramento
              G_TRAVADO_MS    : natural := 0;          -- 0 = sem detector
              G_INVERTE       : boolean := false );
    Port ( clk         : in  STD_LOGIC;
           rst         : in  STD_LOGIC;
           tick_ms     : in  STD_LOGIC;
           entrada     : in  STD_LOGIC;
           sinc        : out STD_LOGIC;
           filtrado    : out STD_LOGIC;
           qualificado : out STD_LOGIC;
           travado     : out STD_LOGIC );
end condiciona_sensor;

architecture Behavioral of condiciona_sensor is
    signal s1, s2    : std_logic := '0';
    attribute ASYNC_REG : string;
    attribute ASYNC_REG of s1 : signal is "TRUE";
    attribute ASYNC_REG of s2 : signal is "TRUE";

    signal s_in      : std_logic;
    signal filt      : std_logic := '0';
    signal cont_filt : integer range 0 to G_FILTRO_CICLOS := 0;
    signal cont_hold : integer range 0 to G_HOLD_MS := 0;
    signal cont_trav : integer range 0 to G_TRAVADO_MS := 0;
begin

process(clk)
begin
    if rising_edge(clk) then
        s1 <= entrada;
        s2 <= s1;
    end if;
end process;

s_in <= not s2 when G_INVERTE else s2;
sinc <= s_in;

process(clk)
begin
    if rising_edge(clk) then
        if rst = '1' then
            filt      <= '0';
            cont_filt <= 0;
        elsif s_in = filt then
            cont_filt <= 0;
        elsif cont_filt >= G_FILTRO_CICLOS then
            filt      <= s_in;
            cont_filt <= 0;
        else
            cont_filt <= cont_filt + 1;
        end if;
    end if;
end process;
filtrado <= filt;

process(clk)
begin
    if rising_edge(clk) then
        if rst = '1' then
            cont_hold <= 0;
            cont_trav <= 0;
        else
            if filt = '1' then
                cont_hold <= G_HOLD_MS;
            elsif tick_ms = '1' and cont_hold /= 0 then
                cont_hold <= cont_hold - 1;
            end if;
            if filt = '0' then
                cont_trav <= 0;
            elsif tick_ms = '1' and cont_trav < G_TRAVADO_MS then
                cont_trav <= cont_trav + 1;
            end if;
        end if;
    end if;
end process;

qualificado <= '1' when (filt = '1' or cont_hold /= 0) else '0';
travado     <= '1' when (G_TRAVADO_MS /= 0 and cont_trav >= G_TRAVADO_MS) else '0';

end Behavioral;