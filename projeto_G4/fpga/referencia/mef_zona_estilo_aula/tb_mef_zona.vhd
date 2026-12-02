----------------------------------------------------------------------------------
-- Universidade Presbiteriana Mackenzie - Sistemas Embarcados
-- Projeto Final - Central de alarme de 4 zonas - Grupo G4
--
-- Testbench : tb_mef_zona - testa a mef_zona contra as tabelas do PDF
-- Responsavel: Pessoa A (FPGA / MEFs)
--
-- Como funciona:
--   - gera o clock de 100 MHz da Basys e liga o atrasador (clk1, clk2, clk3);
--   - liga UMA mef_zona com Tcorr encurtado (50 ciclos de clk2 = 400 us),
--     para a simulacao ficar rapida (na placa o valor e 12500 = 0,1 s);
--   - "aperta" os sensores na ordem dos casos do PDF e confere AL, DEG e o estado;
--   - cada caso escreve "ok" ou "FALHOU" no console. No fim aparece o total de falhas.
--
-- Tempo de simulacao: 6 ms (no Vivado: Run All, ou run 6 ms)
----------------------------------------------------------------------------------

library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity tb_mef_zona is
end tb_mef_zona;

architecture Behavioral of tb_mef_zona is

constant TC : integer := 50;           -- Tcorr da simulacao: 50 x 8 us = 400 us

signal clk : std_logic := '0';
signal clk1, clk2, clk3, spulso : std_logic;

-- entradas da zona
signal s1, s2, f, armada, reconhece : std_logic := '0';
signal en : std_logic := '1';

-- saidas da zona
signal al, deg, pronta : std_logic;
signal eao : std_logic_vector(2 downto 0);

signal falhas : integer := 0;

begin

-- clock de 100 MHz, igual ao da Basys (periodo de 10 ns)
clk <= not clk after 5 ns;

-- atrasador do professor: gera os 3 clocks defasados
atrasador_i: entity work.atrasador
   port map ( clk => clk, clk1 => clk1, clk2 => clk2, clk3 => clk3, spulso => spulso );

-- a zona que esta sendo testada
zona_i: entity work.mef_zona
   generic map ( TCORR => TC )
   port map ( clk1 => clk1, clk2 => clk2, clk3 => clk3,
              s1 => s1, s2 => s2, f => f, en => en,
              armada => armada, reconhece => reconhece,
              al => al, deg => deg, pronta => pronta, eao => eao );

-- roteiro dos testes
process

   -- confere AL, DEG e o estado esperado, e conta as falhas
   procedure confere(caso : string; al_esp, deg_esp : std_logic; ea_esp : std_logic_vector(2 downto 0)) is
   begin
      if (al = al_esp and deg = deg_esp and eao = ea_esp) then
         report "ok      - " & caso severity note;
      else
         report "FALHOU  - " & caso & " (al=" & std_logic'image(al) & " deg=" & std_logic'image(deg) & ")" severity error;
         falhas <= falhas + 1;
      end if;
   end procedure;

begin
   -- 1. central desarmada: zona so monitora
   wait for 100 us;
   confere("1  central desarmada -> MONITORA", '0', '0', "001");

   -- 2. central arma com sensores em repouso
   armada <= '1';  wait for 50 us;
   confere("2  arme com repouso -> VIGIA", '0', '0', "010");

   -- 3. so o sensor 1 (RU = 01): AL sobe na hora, DEG ainda nao
   s1 <= '1';  wait for 40 us;
   confere("3  so sensor 1 -> CONFIRMA, AL imediato", '1', '0', "011");

   -- 4. 01 -> 10 -> 00 dentro da janela: o contador NAO reinicia
   s1 <= '0';  s2 <= '1';  wait for 100 us;
   s2 <= '0';  wait for 100 us;
   confere("4  01 -> 10 -> 00 continua em CONFIRMA", '1', '0', "011");

   -- 5. a janela vence sem confirmacao: AL_DEG
   wait for 250 us;
   confere("5  Tcorr vencido -> AL_DEG", '1', '1', "101");

   -- 6. desarme: AL cai, DEG fica retido
   armada <= '0';  wait for 50 us;
   confere("6  desarme -> MONITORA com DEG retido", '0', '1', "001");

   -- 7. nao arma enquanto o DEG estiver retido
   armada <= '1';  wait for 50 us;
   confere("7  arme recusado com DEG retido", '0', '1', "001");

   -- 8. reconhecimento (BTNU) com a zona em repouso limpa o DEG
   armada <= '0';  reconhece <= '1';  wait for 50 us;
   reconhece <= '0';
   confere("8  reconhecimento limpa o DEG", '0', '0', "001");

   -- 9. os dois sensores dentro do prazo (RU = 11): AL_NORMAL
   armada <= '1';  wait for 50 us;
   s1 <= '1';  wait for 100 us;
   s2 <= '1';  wait for 40 us;
   confere("9  sensor 2 confirma no prazo -> AL_NORMAL", '1', '0', "100");

   -- 10. sensores voltam ao repouso: o AL fica retido ate o desarme
   s1 <= '0';  s2 <= '0';  wait for 600 us;
   confere("10 AL retido ate o desarme", '1', '0', "100");

   -- 11. desarme limpa o alarme
   armada <= '0';  wait for 50 us;
   confere("11 desarme -> MONITORA", '0', '0', "001");

   -- 12. falha sem evidencia: continua vigiando, mas DEG = F
   armada <= '1';  wait for 50 us;
   f <= '1';  wait for 40 us;
   confere("12 falha sem evidencia -> VIGIA com DEG", '0', '1', "010");

   -- 13. falha com evidencia: AL_DEG sem esperar Tcorr
   s2 <= '1';  wait for 40 us;
   confere("13 falha + evidencia -> AL_DEG direto", '1', '1', "101");

   -- volta ao repouso e reconhece
   s2 <= '0';  f <= '0';  armada <= '0';  wait for 50 us;
   reconhece <= '1';  wait for 50 us;  reconhece <= '0';

   -- 14. chave EN em 0: zona isolada
   en <= '0';  wait for 40 us;
   confere("14 EN = 0 -> ISOLADA", '0', '1', "000");

   -- 15. religar a chave com a central armada: continua isolada
   armada <= '1';  en <= '1';  wait for 50 us;
   confere("15 EN = 1 com central armada -> continua ISOLADA", '0', '1', "000");

   -- 16. central desarma: a zona volta a monitorar
   armada <= '0';  wait for 50 us;
   confere("16 central desarmada -> MONITORA", '0', '0', "001");

   wait for 10 us;
   if (falhas = 0) then
      report "FIM: todos os 16 casos passaram" severity note;
   else
      report "FIM: " & integer'image(falhas) & " caso(s) falharam" severity error;
   end if;
   wait;
end process;

end Behavioral;
