----------------------------------------------------------------------------------
-- Projeto Final de Sistemas Embarcados - Grupo G4
-- Modulo:      Display
-- Descricao:   Display de 7 segmentos multiplexado da Basys 3 (4 digitos,
--              anodos e segmentos ativos em 0). Mantem o nome e a porta 'an'
--              do modulo Display do professor e acrescenta 'seg7' e 'dp'.
--              (A porta se chama seg7 porque 'seg' ja e o arme da central.)
--              Versao com generics (G_ZONA, G_REF_BITS): substitui a da
--              Zona 1 sem mudar nada no top_zona1 (os defaults reproduzem
--              o comportamento antigo: zona 1, varredura de ~381 Hz).
--
-- Conteudo, da esquerda para a direita:
--   digito 3: A = armado, d = desarmado, U = disparo (enunciado, slide 20)
--   digito 2: t quando a zona esta em modo TESTE, apagado caso contrario
--   digito 1: numero da zona (generic G_ZONA)
--   digito 0: codigo do estado da MEF (0 a 5); ponto decimal aceso = DEG
--             0 ISOLADA, 1 MONITORA, 2 VIGIA, 3 CONFIRMA, 4 AL_NORMAL, 5 AL_DEG
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity Display is
    Generic ( G_ZONA     : natural range 0 to 9 := 1;      -- numero mostrado no digito 1
              G_REF_BITS : positive := 18 );               -- 18 = ~381 Hz (reduzir so em simulacao)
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
    -- codigos de caractere
    constant C_A     : std_logic_vector(3 downto 0) := "1010";
    constant C_D     : std_logic_vector(3 downto 0) := "1011";
    constant C_U     : std_logic_vector(3 downto 0) := "1100";
    constant C_T     : std_logic_vector(3 downto 0) := "1101";
    constant C_APAGA : std_logic_vector(3 downto 0) := "1110";

    signal cont_ref : unsigned(G_REF_BITS - 1 downto 0) := (others => '0');
    signal sel      : std_logic_vector(1 downto 0);
    signal d3, d2, d1, d0, car : std_logic_vector(3 downto 0);
    signal padrao   : std_logic_vector(6 downto 0);              -- ativo em 1
begin

process(clk)
begin
    if rising_edge(clk) then
        cont_ref <= cont_ref + 1;
    end if;
end process;
sel <= std_logic_vector(cont_ref(G_REF_BITS - 1 downto G_REF_BITS - 2));

d3 <= C_U when al = '1' else
      C_A when armada = '1' else
      C_D;
d2 <= C_T when teste = '1' else C_APAGA;
d1 <= std_logic_vector(to_unsigned(G_ZONA, 4));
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

seg7 <= not padrao;   -- Basys 3: segmentos ativos em 0

end Behavioral;