----------------------------------------------------------------------------------
-- Projeto Final de Sistemas Embarcados - Grupo G4
-- Modulo:      temporizador
-- Origem:      temporizador.vhd do professor (fpga/base_professor), adaptado.
--
-- O que ele faz (igual ao original): quando a unidade_controle da o pulso
-- dtemp, stemp vai a 1 e fica em 1 durante o tempo escolhido nas chaves.
-- A unidade_controle espera stemp subir e depois descer (tempo de saida e
-- atraso de entrada).
--
-- G4 (Fernao) - mudancas e por que:
--  1) ajuste passou de 2 para 3 bits e a tabela foi de 15/30/45/60 s para
--     0/10/20/30/45/60/90/120 s. Enunciado: "atraso de 0 a 120 s".
--  2) Nova saida sem_atraso = 1 quando o tempo escolhido e 0 s. A
--     unidade_controle G4 usa para pular a espera ("com zero, atua no limite
--     de ciclos definido").
--  3) Contagem regressiva (restante) no lugar de timer2/timer3. No original
--     timer2 (range 0 to 1000) estourava depois de ~100 s de uso.
--  4) Um so clock (clk de 100 MHz) com borda de dtemp detectada por
--     amostragem. No original o mesmo processo usava rising_edge(dtemp) e
--     rising_edge(clk2), o que o Vivado nao sintetiza com seguranca.
--  5) O divisor (cont) gera 1 pulso por segundo (G_CICLOS_SEG). No original,
--     cont >= 5_000_000 dava 0,1 s por passo (15 "s" duravam 1,5 s).
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity temporizador is
    Generic ( G_CICLOS_SEG : integer := 100_000_000 );   -- G4: 1 s a 100 MHz (menor no testbench)
    Port ( clk : in STD_LOGIC;
           dtemp : in STD_LOGIC;
           seg: in std_logic;
           stemp : out STD_LOGIC;
           sem_atraso : out STD_LOGIC;                     -- G4: 1 quando o tempo escolhido e 0 s
           ajuste : in STD_LOGIC_VECTOR (2 downto 0));     -- G4: era (1 downto 0)

  signal cont: integer range 0 to G_CICLOS_SEG := 0;
  signal seg1s, dtemp_ant, stemp2: std_logic :='0';      -- G4: seg1s substitui clk2
  signal timer: integer range 0 to 120 :=0;              -- segundos
  signal restante: integer range 0 to 120 :=0;           -- G4: substitui timer2/timer3

end temporizador;

architecture Behavioral of temporizador is

begin

with ajuste select                                       -- G4: tabela de 0 a 120 s
    timer <= 0   when "000",
             10  when "001",
             20  when "010",
             30  when "011",
             45  when "100",
             60  when "101",
             90  when "110",
             120 when others;

sem_atraso <= '1' when timer = 0 else '0';

-- divisor: 1 pulso por segundo
process(clk)
begin
if rising_edge(clk) then
     seg1s <= '0';
     if cont >= G_CICLOS_SEG - 1 then
          cont <= 0;
          seg1s <= '1';
     else
          cont <= cont + 1;
     end if;
 end if;
 end process;

-- contagem do tempo
process(clk)
begin
if rising_edge(clk) then
    dtemp_ant <= dtemp;
    if (seg = '0') then                                  -- desarmou: cancela
        restante <= 0;
        stemp2 <= '0';
    elsif dtemp = '1' and dtemp_ant = '0' then           -- borda de subida de dtemp
        restante <= timer;
        if timer > 0 then
            stemp2 <= '1';
        end if;
    elsif seg1s = '1' and restante > 0 then
        restante <= restante - 1;
        if restante = 1 then
            stemp2 <= '0';
        end if;
    end if;
end if;
end process;

stemp <= stemp2;

end Behavioral;
