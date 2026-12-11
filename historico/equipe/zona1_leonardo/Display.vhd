----------------------------------------------------------------------------------
-- Display: 7 segmentos multiplexado da Basys 3 (anodos e segmentos ativos em 0).
-- digito 3: A = armado, d = desarmado, U = disparo
-- digito 2: t em modo TESTE
-- digito 1: numero da zona (1)
-- digito 0: estado da MEF (0 a 5); ponto decimal aceso = DEG
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity Display is
    Port ( clk    : in  STD_LOGIC;
           armada : in  STD_LOGIC;
           al     : in  STD_LOGIC;
           deg    : in  STD_LOGIC;
           teste  : in  STD_LOGIC;
           ea     : in  STD_LOGIC_VECTOR(2 downto 0);
           an     : out STD_LOGIC_VECTOR(3 downto 0);
           seg7   : out STD_LOGIC_VECTOR(6 downto 0);   -- (6..0) = g f e d c b a
           dp     : out STD_LOGIC );
end Display;

architecture Behavioral of Display is
    constant C_A     : std_logic_vector(3 downto 0) := "1010";
    constant C_D     : std_logic_vector(3 downto 0) := "1011";
    constant C_U     : std_logic_vector(3 downto 0) := "1100";
    constant C_T     : std_logic_vector(3 downto 0) := "1101";
    constant C_APAGA : std_logic_vector(3 downto 0) := "1110";

    signal cont_ref : unsigned(17 downto 0) := (others => '0');
    signal sel      : std_logic_vector(1 downto 0);
    signal d3, d2, d1, d0, car : std_logic_vector(3 downto 0);
    signal padrao   : std_logic_vector(6 downto 0);
begin

process(clk)
begin
    if rising_edge(clk) then
        cont_ref <= cont_ref + 1;
    end if;
end process;
sel <= std_logic_vector(cont_ref(17 downto 16));

d3 <= C_U when al = '1' else
      C_A when armada = '1' else
      C_D;
d2 <= C_T when teste = '1' else C_APAGA;
d1 <= "0001";
d0 <= '0' & ea;

with sel select
    car <= d0 when "00",
           d1 when "01",
           d2 when "10",
           d3 when others;

with sel select
    an <= "1110" when "00",
          "1101" when "01",
          "1011" when "10",
          "0111" when others;

dp <= not deg when sel = "00" else '1';

--                    gfedcba
with car select
    padrao <= "0111111" when "0000",   -- 0
              "0000110" when "0001",   -- 1
              "1011011" when "0010",   -- 2
              "1001111" when "0011",   -- 3
              "1100110" when "0100",   -- 4
              "1101101" when "0101",   -- 5
              "1111101" when "0110",   -- 6
              "0000111" when "0111",   -- 7
              "1111111" when "1000",   -- 8
              "1101111" when "1001",   -- 9
              "1110111" when C_A,      -- A
              "1011110" when C_D,      -- d
              "0111110" when C_U,      -- U
              "1111000" when C_T,      -- t
              "0000000" when others;   -- apagado

seg7 <= not padrao;

end Behavioral;