----------------------------------------------------------------------------------
-- Projeto Final de Sistemas Embarcados - Grupo G4
-- Modulo:      tick_1ms
-- Descricao:   Base de tempo. Gera um pulso de 1 ciclo de clock a cada
--              G_DIVISOR ciclos. Com clk = 100 MHz e G_DIVISOR = 100_000,
--              o pulso ocorre a cada 1 ms. Todos os tempos da zona
--              (Tcorr, diagnostico, estiramento etc.) sao contados nesse tick.
--
-- Diferenca em relacao ao 'atrasador' do professor: aqui NAO se gera um novo
-- clock (clki), e sim um pulso de habilitacao (clock enable). Todo o projeto
-- roda no mesmo clk de 100 MHz, o que facilita fechar o timing no Vivado.
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity tick_1ms is
    Generic ( G_DIVISOR : positive := 100_000 );   -- 100 MHz / 100_000 = 1 kHz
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