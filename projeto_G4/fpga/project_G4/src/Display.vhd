----------------------------------------------------------------------------------
-- Display: controla os 4 digitos de 7 segmentos da Basys 3.
--
-- O que aparece (da esquerda para a direita):
--   digito 3: d = desarmada, A = armada, U = disparo (ou alarme na zona exibida)
--   digito 2: t = modo teste ligado (SW6); apagado no uso normal
--   digito 1: numero da zona exibida (1 a 4, escolhida em SW5..SW4)
--   digito 0: estado da maquina dessa zona (0 a 5); ponto aceso = DEG (falha)
--
-- Multiplexacao: os 4 digitos compartilham os mesmos 7 fios de segmento. So um
-- digito fica ligado por vez (anodo em '0'), trocando a cada ~0,65 ms. O ciclo
-- completo leva ~2,6 ms (~380 vezes por segundo): rapido demais para o olho,
-- que ve os 4 acesos ao mesmo tempo.
--
-- Na Basys 3 os anodos (an) e os segmentos (seg7) sao ativos em '0'.
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity Display is
    Port ( clk      : in  STD_LOGIC;                      -- 100 MHz
           armada   : in  STD_LOGIC;                      -- central armada (A)
           al       : in  STD_LOGIC;                      -- disparo ou alarme na zona exibida (U)
           deg      : in  STD_LOGIC;                      -- DEG da zona exibida (ponto)
           teste    : in  STD_LOGIC;                      -- modo teste (t)
           zona_num : in  STD_LOGIC_VECTOR(3 downto 0);   -- 1 a 4
           ea       : in  STD_LOGIC_VECTOR(2 downto 0);   -- estado da zona (0 a 5)
           an       : out STD_LOGIC_VECTOR(3 downto 0);   -- anodos: qual digito esta ligado
           seg7     : out STD_LOGIC_VECTOR(6 downto 0);   -- (6..0) = g f e d c b a
           dp       : out STD_LOGIC );                    -- ponto decimal
end Display;

architecture Behavioral of Display is
    -- Codigos internos dos caracteres que nao sao numeros (10 a 14)
    constant C_A     : std_logic_vector(3 downto 0) := "1010";
    constant C_D     : std_logic_vector(3 downto 0) := "1011";
    constant C_U     : std_logic_vector(3 downto 0) := "1100";
    constant C_T     : std_logic_vector(3 downto 0) := "1101";
    constant C_APAGA : std_logic_vector(3 downto 0) := "1110";

    signal cont_ref : unsigned(17 downto 0) := (others => '0');   -- contador livre de varredura
    signal sel      : std_logic_vector(1 downto 0);               -- digito ligado agora (0 a 3)
    signal d3, d2, d1, d0, car : std_logic_vector(3 downto 0);    -- caractere de cada digito; car = o do digito ligado
    signal padrao   : std_logic_vector(6 downto 0);               -- segmentos acesos (1 = aceso, antes de inverter)
begin

-- Contador livre de 18 bits a 100 MHz. Os 2 bits mais altos mudam a cada
-- 2^16 ciclos (~0,65 ms) e escolhem o digito.
process(clk)
begin
    if rising_edge(clk) then
        cont_ref <= cont_ref + 1;
    end if;
end process;

sel <= std_logic_vector(cont_ref(17 downto 16));

-- Digito 3: U = disparo, A = armado, d = desarmado
d3 <= C_U when al = '1' else
      C_A when armada = '1' else
      C_D;

-- Digito 2: t = modo TESTE ativo
d2 <= C_T when teste = '1' else C_APAGA;

-- Digito 1: numero da zona selecionada (1 a 4)
d1 <= zona_num;

-- Digito 0: estado atual da MEF da zona (0 a 5)
d0 <= '0' & ea;

-- Multiplexador: escolhe o caractere do digito ligado agora
with sel select
    car <= d0 when "00",
           d1 when "01",
           d2 when "10",
           d3 when others;

-- Liga so o anodo do digito da vez (ativo em '0')
with sel select
    an <= "1110" when "00",
          "1101" when "01",
          "1011" when "10",
          "0111" when others;

-- Ponto decimal aceso no digito 0 indica DEG = 1
dp <= not deg when sel = "00" else '1';

-- Decodificador de 7 segmentos: caractere -> segmentos acesos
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

-- Os segmentos da Basys 3 acendem em '0': inverte o padrao
seg7 <= not padrao;

end Behavioral;
