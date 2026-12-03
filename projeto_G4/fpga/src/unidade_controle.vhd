----------------------------------------------------------------------------------
-- Company:
-- Engineer:
--
-- Create Date: 13.11.2024 21:01:28
-- Design Name:
-- Module Name: unidade_controle - Behavioral
-- Project Name:
-- Target Devices:
-- Tool Versions:
-- Description:
--
-- Dependencies:
--
-- Revision:
-- Revision 0.01 - File Created
-- Additional Comments:
--
----------------------------------------------------------------------------------
-- G4 (Projeto Final, Grupo G4) - MEF CENTRAL adaptada do arquivo do professor
-- Original: fpga/base_professor/unidade_controle.vhd
-- Responsavel: Pessoa A
-- Toda linha mudada ou nova esta marcada com "-- G4:". O resto e o original.
--
-- Resumo das mudancas (detalhes em docs/fpga_mudancas.md):
--  1. z1..z4 agora sao os AL das 4 mef_zona (antes eram os sensores direto).
--  2. Qualquer zona inicia o atraso (antes so a z1; z2..z4 disparavam na hora).
--     O PDF pede: "O primeiro AL_Z inicia o atraso de 0 a 120 s".
--  3. Arme so e aceito com as 4 zonas prontas (entradas pronta1..pronta4).
--  4. Atraso zero (entrada sem_atraso): pula o temporizador e dispara direto.
--  5. Saida "armada" para as mef_zona e saida "eao" (estado) para o display.
--  6. No fim do atraso, so o desarme cancela o disparo (o AL fica retido na zona).
--  7. Entrada "dispara" (comando DISPARAR: panico por voz ou IA): vai direto ao disparo de
--     qualquer estado armado ou desarmado, sem tempo de saida nem atraso. O desarme
--     continua tendo prioridade.
--
-- Estados (os mesmos codigos do original):
--  0000 desarmado | 0001 inicia tempo de saida | 0010 espera o temporizador ligar
--  0011 contando o tempo de saida | 0100 armado (vigiando)
--  0101 inicia o atraso | 0110 espera o temporizador ligar | 0111 contando o atraso
--  1000 disparo (som + contramedidas) | 1001 a 1111 invalidos -> 0000
----------------------------------------------------------------------------------


library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

-- Uncomment the following library declaration if using
-- arithmetic functions with Signed or Unsigned values
--use IEEE.NUMERIC_STD.ALL;

-- Uncomment the following library declaration if instantiating
-- any Xilinx leaf cells in this code.
--library UNISIM;
--use UNISIM.VComponents.all;

entity unidade_controle is
    Port ( clk : in STD_LOGIC;
           stemp : in STD_LOGIC;
           dtemp : out STD_LOGIC;
           z1, z2, z3, z4 : in STD_LOGIC;                  -- G4: agora sao os AL das mef_zona
           pronta1, pronta2, pronta3, pronta4 : in STD_LOGIC; -- G4: zona em repouso (pode armar)
           sem_atraso : in STD_LOGIC;                      -- G4: 1 quando o atraso configurado e 0 s
           dispara : in STD_LOGIC;                         -- G4: DISPARAR vindo da ESP32 (IA)
           armada : out STD_LOGIC;                         -- G4: avisa as mef_zona que a central armou
           alarme : out STD_LOGIC;
           esp32 : out STD_LOGIC;
           eao: out std_logic_vector(3 downto 0);          -- G4: era comentada; agora vai para o display
           seg : in STD_LOGIC);

   signal ea: std_logic_vector(3 downto 0) := "0000";
   signal clk1, clk2, clk3, spulso: std_logic;
   signal stempi, z1i, z2i, z3i, z4i, segi: std_logic;
   signal prontasi, sem_atrasoi, alguma_zona: std_logic;   -- G4: entradas novas amostradas
   signal disparai: std_logic := '0';                      -- G4
   signal dtempi, esp32i: std_logic;

end unidade_controle;

architecture Behavioral of unidade_controle is

component atrasador is
    Port ( clk : in STD_LOGIC;
       clk1 : out STD_LOGIC;
       clk2 : out STD_LOGIC;
       clk3 : out STD_LOGIC;
       spulso : out STD_LOGIC);
end component;


begin

atrasadori: atrasador
  port map(
    clk => clk,
    clk1 => clk1,
    clk2 => clk2,
    clk3 => clk3,
    spulso => spulso
    );

process(clk1)
begin
   if rising_edge(clk1) then
      stempi <= stemp;
      z1i <= z1;
      z2i <= z2;
      z3i <= z3;
      z4i <= z4;
      segi <= seg;
      prontasi <= pronta1 and pronta2 and pronta3 and pronta4; -- G4: todas prontas
      sem_atrasoi <= sem_atraso;                               -- G4
      disparai <= dispara;                                     -- G4
  end if;
end process;

alguma_zona <= z1i or z2i or z3i or z4i;  -- G4: duas zonas no mesmo ciclo caem aqui juntas

process(clk2)
begin
   if rising_edge(clk2) then

if (ea="1001" or ea="1010" or ea="1011" or ea="1100" or ea="1101" or ea="1110" or ea="1111") then
    ea <= "0000";
end if;

if (ea="0000") then
    if (segi='1' and disparai='1') then   -- G4: panico com a central desarmada
        ea <= "1000";
    elsif (segi='1' and prontasi='1') then   -- G4: so arma com as 4 zonas prontas
        ea <="0001";
    else
        ea <="0000";
    end if;
end if;

if (ea="0001") then
  if (disparai='1') then                  -- G4: panico
    ea <= "1000";
  elsif (sem_atrasoi='1') then            -- G4: atraso zero: arma sem tempo de saida
    ea <= "0100";
  else
    ea <= "0010";
  end if;
end if;

if (ea="0010") then
  if (segi='0') then                      -- G4: desarme durante a contagem volta ao inicio
      ea <= "0000";
  elsif (disparai='1') then               -- G4: panico no tempo de saida
      ea <= "1000";
  elsif stempi='0' then
      ea <= "0010";
      else
      ea <= "0011";
  end if;
end if;

if (ea="0011") then
  if (segi='0') then                      -- G4: desarme durante a contagem volta ao inicio
      ea <= "0000";
  elsif (disparai='1') then               -- G4: panico no tempo de saida
      ea <= "1000";
  elsif stempi='1' then
      ea <= "0011";
      else
      ea <= "0100";
  end if;
end if;

if (ea="0100") then
  if (segi='1' and alguma_zona='0' and disparai='0') then  -- G4: as 4 zonas em vez de z1..z4 separadas
  ea <= "0100";
  elsif (segi='0') then
  ea <= "0000";
  elsif (disparai='1') then               -- G4: DISPARAR da IA: alarme ja
  ea <= "1000";
  elsif (sem_atrasoi='1') then            -- G4: atraso zero: dispara direto
  ea <= "1000";
  else
  ea <= "0101";                           -- G4: qualquer zona inicia o atraso (antes so a z1)
  end if;
end if;

if (ea="0101") then
   if (segi='1' and disparai='1') then    -- G4: DISPARAR da IA durante o atraso
      ea <= "1000";
   else
      ea <= "0110";
   end if;
end if;

if (ea="0110") then
  if (segi='0') then                      -- G4: desarme cancela o atraso
      ea <= "0000";
  elsif (disparai='1') then               -- G4: DISPARAR da IA durante o atraso
      ea <= "1000";
  elsif stempi='0' then
      ea <= "0110";
      else
      ea <= "0111";
  end if;
end if;

if (ea="0111") then
  if stempi='1' and segi='1' and disparai='0' then  -- G4: continua contando enquanto armada
      ea <= "0111";
      elsif (segi='0') then               -- G4: so o desarme cancela (antes: ou z1 voltar a 0)
      ea <= "0000";
      else
      ea <= "1000";
  end if;
end if;

if (ea="1000") then
  if (segi='1') then
    ea <= "1000";
    else
    ea <= "0000";
  end if;
end if;
end if;
end process;

process(clk3)
begin
if rising_edge(clk3) then

if (ea="0000") then
   dtempi <= '0';
   alarme <= '0';
   esp32i <= '0';
   armada <= '0';                         -- G4
end if;

if (ea="0001") then
   dtempi <= '1';
   alarme <= '0';
   esp32i <= '0';
   armada <= '0';                         -- G4: durante o tempo de saida as zonas ainda nao vigiam
end if;

if (ea="0010") then
   dtempi <= '0';
   alarme <= '0';
   esp32i <= '0';
   armada <= '0';                         -- G4
end if;

if (ea="0011") then
   dtempi <= '0';
   alarme <= '0';
   esp32i <= '0';
   armada <= '0';                         -- G4
end if;

if (ea="0100") then
   dtempi <= '0';
   alarme <= '0';
   esp32i <= '0';
   armada <= '1';                         -- G4: a partir daqui as zonas vigiam
end if;

if (ea="0101") then
   dtempi <= '1';
   alarme <= '0';
   esp32i <= '0';
   armada <= '1';                         -- G4
end if;

if (ea="0110") then
   dtempi <= '0';
   alarme <= '0';
   esp32i <= '0';
   armada <= '1';                         -- G4
end if;

if (ea="0111") then
   dtempi <= '0';
   alarme <= '0';
   esp32i <= '0';
   armada <= '1';                         -- G4
end if;

if (ea="1000") then
   dtempi <= '0';
   alarme <= '1';
   esp32i <= '1';
   armada <= '1';                         -- G4
end if;

if (ea="1001" or ea="1010" or ea="1011" or ea="1100" or ea="1101" or ea="1110" or ea="1111") then
dtempi <= '0';
alarme <= '0';
esp32i <= '0';
armada <= '0';                            -- G4
end if;

end if;
end process;

esp32 <= spulso and esp32i;
dtemp <= dtempi and spulso;
eao <= ea;                                -- G4: era comentada no original

end Behavioral;
