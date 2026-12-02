----------------------------------------------------------------------------------
-- tick_1ms: pulso de 1 ciclo a cada G_DIVISOR ciclos (clock enable, sem novo clock).
-- 100 MHz / 100_000 = 1 ms.
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity tick_1ms is
    Generic ( G_DIVISOR : positive := 100_000 );
    Port ( clk  : in  STD_LOGIC;
           rst  : in  STD_LOGIC;
           tick : out STD_LOGIC );
end tick_1ms;

architecture Behavioral of tick_1ms is
    signal cont : integer range 0 to G_DIVISOR - 1 := 0;
begin

process(clk)
begin
    if rising_edge(clk) then
        if rst = '1' then
            cont <= 0;
            tick <= '0';
        elsif cont = G_DIVISOR - 1 then
            cont <= 0;
            tick <= '1';
        else
            cont <= cont + 1;
            tick <= '0';
        end if;
    end if;
end process;

end Behavioral;