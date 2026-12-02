----------------------------------------------------------------------------------
-- Universidade Presbiteriana Mackenzie - Sistemas Embarcados
-- Projeto Final - Central de alarme de 4 zonas - Grupo G4
--
-- Modulo     : mef_zona - Maquina de estados de UMA zona (2 sensores)
-- Responsavel: Pessoa A (FPGA / MEFs)
-- Uso        : 4 instancias no Block Design (Z1, Z2, Z3 e Z4)
--
-- Segue o mesmo esquema da unidade_controle vista em aula:
--   clk1 -> amostra as entradas
--   clk2 -> calcula o proximo estado (ea)
--   clk3 -> atualiza as saidas (MEF de Moore)
-- Os tres clocks vem do atrasador (clk1, clk2 e clk3 a 125 kHz, periodo de 8 us).
--
-- Estados (tabelas de transicao do PDF do projeto):
--   000 ISOLADA   : zona desligada pela chave EN          AL=0 DEG=1
--   001 MONITORA  : central desarmada, so diagnostico      AL=0 DEG=F
--   010 VIGIA     : central armada, sensores em repouso    AL=0 DEG=F
--   011 CONFIRMA  : 1 sensor disparou, espera o 2o (Tcorr) AL=1 DEG=0
--   100 AL_NORMAL : os 2 sensores confirmaram              AL=1 DEG=0
--   101 AL_DEG    : sem confirmacao ate Tcorr, ou falha    AL=1 DEG=1
--   110 e 111     : estados invalidos -> voltam para 000
----------------------------------------------------------------------------------

library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity mef_zona is
    Generic ( TCORR : integer := 12500 );  -- janela de confirmacao em ciclos de clk2
                                           -- 12500 x 8 us = 0,1 s (valor do PDF)
    Port ( clk1, clk2, clk3 : in STD_LOGIC;  -- clocks defasados do atrasador
           s1        : in STD_LOGIC;  -- sensor 1 ja filtrado (R da tabela do PDF)
           s2        : in STD_LOGIC;  -- sensor 2 ja filtrado (U da tabela do PDF)
           f         : in STD_LOGIC;  -- falha diagnosticada (cabo, sem eco, travado)
           en        : in STD_LOGIC;  -- 1 = zona habilitada, 0 = isolada (chave SW)
           armada    : in STD_LOGIC;  -- 1 = central armada (vem da unidade_controle)
           reconhece : in STD_LOGIC;  -- botao que reconhece o DEG retido (BTNU)
           al        : out STD_LOGIC; -- alarme da zona
           deg       : out STD_LOGIC; -- zona degradada
           pronta    : out STD_LOGIC; -- 1 = zona em repouso, a central pode armar
           eao       : out STD_LOGIC_VECTOR (2 downto 0)); -- estado atual (LEDs/ESP/ILA)
end mef_zona;

architecture Behavioral of mef_zona is

signal ea : std_logic_vector(2 downto 0) := "000";           -- estado atual
signal s1i, s2i, fi, eni, armi, reci : std_logic := '0';      -- entradas amostradas
signal t : integer range 0 to TCORR := 0;                     -- contador da janela Tcorr
signal deg_ret : std_logic := '0';                            -- DEG retido ate reconhecer

begin

-- Processo 1 (clk1): amostra as entradas
-- Assim a MEF so enxerga valores estaveis no momento da transicao (clk2).
process(clk1)
begin
   if rising_edge(clk1) then
      s1i  <= s1;
      s2i  <= s2;
      fi   <= f;
      eni  <= en;
      armi <= armada;
      reci <= reconhece;
   end if;
end process;

-- Processo 2 (clk2): proximo estado, contador Tcorr e DEG retido
process(clk2)
begin
   if rising_edge(clk2) then

   -- estados invalidos voltam para o inicio (auto-recuperacao, como no defasador)
   if (ea="110" or ea="111") then
      ea <= "000";
   end if;

   -- ISOLADA: so volta a monitorar com a central desarmada
   if (ea="000") then
      if (armi='0') then
         ea <= "001";
      end if;
   end if;

   -- MONITORA: vai para VIGIA quando a central arma e a zona esta em repouso
   if (ea="001") then
      if (armi='1' and fi='0' and s1i='0' and s2i='0' and deg_ret='0') then
         ea <= "010";
      end if;
   end if;

   -- VIGIA: primeira evidencia decide o caminho
   if (ea="010") then
      if (armi='0') then
         ea <= "001";                          -- desarme
      elsif (fi='1' and (s1i='1' or s2i='1')) then
         ea <= "101";                          -- falha + evidencia: AL_DEG sem esperar
      elsif (s1i='1' and s2i='1') then
         ea <= "100";                          -- RU = 11: confirmado na hora
      elsif (s1i='1' or s2i='1') then
         ea <= "011";                          -- RU = 01 ou 10: abre a janela
         t <= 0;
      end if;
   end if;

   -- CONFIRMA: espera o segundo sensor ate Tcorr
   -- 01 -> 10 ou volta a 00 NAO reiniciam t (t so zera ao entrar aqui)
   if (ea="011") then
      if (armi='0') then
         ea <= "001";                          -- desarme
      elsif (fi='1') then
         ea <= "101";                          -- falha diagnosticada nao espera
      elsif (s1i='1' and s2i='1') then
         ea <= "100";                          -- RU = 11 no prazo (prioridade no limite)
      elsif (t >= TCORR) then
         ea <= "101";                          -- prazo vencido sem confirmacao
      else
         t <= t + 1;
      end if;
   end if;

   -- AL_NORMAL: alarme retido ate o desarme
   if (ea="100") then
      if (armi='0') then
         ea <= "001";
      elsif (fi='1') then
         ea <= "101";                          -- AL retido + falha -> AL_DEG
      end if;
   end if;

   -- AL_DEG: alarme retido ate o desarme; o DEG continua retido depois
   if (ea="101") then
      deg_ret <= '1';
      if (armi='0') then
         ea <= "001";
      end if;
   end if;

   -- DEG retido so sai com reconhecimento e teste valido (desarmada, sem falha, em repouso)
   if (ea="001" and reci='1' and fi='0' and s1i='0' and s2i='0') then
      deg_ret <= '0';
   end if;

   -- EN = 0 vale em qualquer estado (fica por ultimo para ter prioridade)
   if (eni='0') then
      ea <= "000";
   end if;

   end if;
end process;

-- Processo 3 (clk3): saidas da MEF de Moore
process(clk3)
begin
   if rising_edge(clk3) then

   if (ea="000") then          -- ISOLADA
      al <= '0';
      deg <= '1';
      pronta <= '1';           -- zona isolada nao impede o arme
   end if;

   if (ea="001") then          -- MONITORA
      al <= '0';
      deg <= fi or deg_ret;
      pronta <= not(fi) and not(s1i) and not(s2i) and not(deg_ret);
   end if;

   if (ea="010") then          -- VIGIA
      al <= '0';
      deg <= fi;
      pronta <= '1';
   end if;

   if (ea="011") then          -- CONFIRMA
      al <= '1';
      deg <= '0';
      pronta <= '0';
   end if;

   if (ea="100") then          -- AL_NORMAL
      al <= '1';
      deg <= '0';
      pronta <= '0';
   end if;

   if (ea="101") then          -- AL_DEG
      al <= '1';
      deg <= '1';
      pronta <= '0';
   end if;

   if (ea="110" or ea="111") then
      al <= '0';
      deg <= '0';
      pronta <= '0';
   end if;

   end if;
end process;

eao <= ea;

end Behavioral;
