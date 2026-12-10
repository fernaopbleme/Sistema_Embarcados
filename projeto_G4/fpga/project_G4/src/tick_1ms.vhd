----------------------------------------------------------------------------------
-- tick_1ms: pulso de 1 ciclo a cada G_DIVISOR ciclos (clock enable, sem novo clock).
-- 100 MHz / 100_000 = 1 ms.
--
-- Para que serve: e a base de tempo de todo o projeto. Os filtros, os tempos de
-- confirmacao (Tcorr), o atraso de entrada e o diagnostico das zonas contam
-- "quantos ticks de 1 ms passaram".
--
-- Por que um pulso e nao um clock novo: todos os blocos continuam no MESMO clock
-- de 100 MHz e so "andam" quando tick = '1'. Isso evita criar dominios de clock
-- diferentes (que exigiriam sincronizacao entre eles) e e a pratica recomendada
-- em FPGA: clock enable em vez de dividir o clock.
--
--   clk  : ___|-|_|-|_|-|_ ... _|-|_|-|_|-|_   (100 MHz, periodo de 10 ns)
--   tick : _______________ ... ___|---|______   (fica em '1' por 1 ciclo a cada 1 ms)
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity tick_1ms is
    Generic ( G_DIVISOR : positive := 100_000 );   -- ciclos por tick (100_000 x 10 ns = 1 ms)
    Port ( clk  : in  STD_LOGIC;                   -- clock de 100 MHz da Basys 3
           rst  : in  STD_LOGIC;                   -- reset sincrono (BTNU)
           tick : out STD_LOGIC );                 -- pulso de 1 ciclo a cada 1 ms
end tick_1ms;

architecture Behavioral of tick_1ms is
    -- contador de 0 ate G_DIVISOR - 1 (0 a 99_999)
    signal cont : integer range 0 to G_DIVISOR - 1 := 0;
begin

-- Contador livre: conta os ciclos; quando chega ao ultimo valor, volta a 0 e
-- gera o pulso tick por exatamente 1 ciclo.
process(clk)
begin
    if rising_edge(clk) then
        if rst = '1' then
            cont <= 0;
            tick <= '0';
        elsif cont = G_DIVISOR - 1 then      -- chegou a 1 ms
            cont <= 0;
            tick <= '1';                     -- avisa todos os blocos: passou 1 ms
        else
            cont <= cont + 1;
            tick <= '0';
        end if;
    end if;
end process;

end Behavioral;
