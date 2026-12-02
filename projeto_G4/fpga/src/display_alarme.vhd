----------------------------------------------------------------------------------
-- Projeto Final de Sistemas Embarcados - Grupo G4
-- Modulo:      display_alarme
-- Origem:      Display.vhd do Leonardo (fpga/equipe/zona3_leonardo), que ja
--              faz a varredura dos 4 digitos e desenha A, d, U e t.
--              (O Display.vhd do professor so apaga os anodos.)
--
-- G4 (Fernao) - mudancas e por que: a central tem 4 zonas, entao
--   1) digito 3: A = armada, d = desarmada, U = disparo (atraso ou alarme),
--      agora vindo da unidade_controle e nao de uma zona so;
--   2) digitos 1 e 0 mostram UMA zona por vez (numero e estado da mef_zona,
--      ponto = DEG) e trocam a cada 1 s. Se alguma zona esta em alarme, so
--      as zonas em alarme entram no rodizio: o display mostra quais zonas
--      foram violadas, como pede o enunciado;
--   3) digito 2: t no modo TESTE;
--   4) novo caractere "-" para "nenhuma zona habilitada".
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity display_alarme is
    Generic ( G_TROCA_MS : natural := 1_000;     -- tempo de cada zona no rodizio
              G_REF_BITS : positive := 18 );     -- varredura ~380 Hz a 100 MHz
    Port ( clk     : in  STD_LOGIC;
           rst     : in  STD_LOGIC;
           tick_ms : in  STD_LOGIC;
           armada  : in  STD_LOGIC;                      -- central armada
           disparo : in  STD_LOGIC;                      -- atraso de entrada ou alarme
           teste   : in  STD_LOGIC;
           en      : in  STD_LOGIC_VECTOR(4 downto 1);   -- zonas habilitadas
           al      : in  STD_LOGIC_VECTOR(4 downto 1);
           deg     : in  STD_LOGIC_VECTOR(4 downto 1);
           ea_z1, ea_z2, ea_z3, ea_z4 : in STD_LOGIC_VECTOR(2 downto 0);
           an      : out STD_LOGIC_VECTOR(3 downto 0);
           seg7    : out STD_LOGIC_VECTOR(6 downto 0);   -- (6..0) = g f e d c b a
           dp      : out STD_LOGIC );
end display_alarme;

architecture Behavioral of display_alarme is
    constant C_A     : std_logic_vector(3 downto 0) := "1010";
    constant C_D     : std_logic_vector(3 downto 0) := "1011";
    constant C_U     : std_logic_vector(3 downto 0) := "1100";
    constant C_T     : std_logic_vector(3 downto 0) := "1101";
    constant C_APAGA : std_logic_vector(3 downto 0) := "1110";
    constant C_TRACO : std_logic_vector(3 downto 0) := "1111";   -- G4

    signal cont_ref : unsigned(G_REF_BITS - 1 downto 0) := (others => '0');
    signal sel      : std_logic_vector(1 downto 0);
    signal d3, d2, d1, d0, car : std_logic_vector(3 downto 0);
    signal padrao   : std_logic_vector(6 downto 0);

    -- G4: rodizio das zonas
    signal mascara  : std_logic_vector(4 downto 1);
    signal zona     : integer range 1 to 4 := 1;
    signal cont_ms  : integer range 0 to G_TROCA_MS := 0;
    signal ea_sel   : std_logic_vector(2 downto 0);
    signal deg_sel  : std_logic;
begin

-- varredura dos digitos (Leonardo)
process(clk)
begin
    if rising_edge(clk) then
        cont_ref <= cont_ref + 1;
    end if;
end process;
sel <= std_logic_vector(cont_ref(G_REF_BITS - 1 downto G_REF_BITS - 2));

-- G4: quem entra no rodizio: zonas em alarme; se nenhuma, as habilitadas
mascara <= al when al /= "0000" else en;

process(clk)
    variable prox : integer range 1 to 4;
begin
    if rising_edge(clk) then
        if rst = '1' then
            zona <= 1; cont_ms <= 0;
        else
            if tick_ms = '1' then
                if cont_ms >= G_TROCA_MS - 1 then
                    cont_ms <= 0;
                    -- proxima zona marcada na mascara, depois da atual
                    prox := zona;
                    for i in 1 to 4 loop
                        prox := (prox mod 4) + 1;
                        exit when mascara(prox) = '1';
                    end loop;
                    zona <= prox;
                else
                    cont_ms <= cont_ms + 1;
                end if;
            end if;
            -- a zona mostrada saiu da mascara (ex.: alarme em outra zona): troca ja
            if mascara(zona) = '0' and mascara /= "0000" then
                cont_ms <= G_TROCA_MS - 1;
            end if;
        end if;
    end if;
end process;

with zona select
    ea_sel <= ea_z1 when 1, ea_z2 when 2, ea_z3 when 3, ea_z4 when others;
deg_sel <= deg(zona);

d3 <= C_U when disparo = '1' else
      C_A when armada = '1' else
      C_D;
d2 <= C_T when teste = '1' else C_APAGA;
d1 <= std_logic_vector(to_unsigned(zona, 4)) when mascara /= "0000" else C_TRACO;
d0 <= '0' & ea_sel                            when mascara /= "0000" else C_TRACO;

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

dp <= not deg_sel when (sel = "00" and mascara /= "0000") else '1';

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
              "1000000" when C_TRACO,  -- -  (G4)
              "0000000" when others;   -- apagado

seg7 <= not padrao;

end Behavioral;
