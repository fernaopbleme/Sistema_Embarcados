----------------------------------------------------------------------------------
-- Projeto Final de Sistemas Embarcados - Grupo G4
-- Testbench:   tb_top_zona3  (Simulation Only)
-- Descricao:   Teste de integracao do top_zona3 a partir dos PINOS:
--              feixe alinhado em repouso (opt = 1), glitch no feixe
--              ignorado, corte valido do feixe, estiramento, confirmacao
--              pelo toque, desarme, so toque -> AL_DEG, botao de
--              reconhecimento, receptor desconectado gerando F, toque
--              travado gerando F, modo TESTE, isolamento e o digito "3".
--              Generics reduzidos para simular rapido:
--              1 "ms" = 10 ciclos = 100 ns; Tcorr (SW9..8 = 00) = 100 "ms" = 10 us.
--              No Vivado: Run All (termina sozinho, ~110 us).
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity tb_top_zona3 is
end tb_top_zona3;

architecture sim of tb_top_zona3 is
    constant T_CLK : time := 10 ns;
    constant T_MS  : time := 100 ns;     -- 1 "ms" simulado

    signal clk : std_logic := '0';
    signal seg, en_z3, teste, forca_toq, forca_opt, falha_inj : std_logic := '0';
    signal tcorr_sel : std_logic_vector(1 downto 0) := "00";
    signal btnC, btnU : std_logic := '0';
    signal toq : std_logic := '0';       -- sem toque
    signal opt : std_logic := '1';       -- receptor recebendo o feixe (repouso)
    signal al_z3, deg_z3, dp : std_logic;
    signal led  : std_logic_vector(14 downto 1);
    signal an   : std_logic_vector(3 downto 0);
    signal seg7 : std_logic_vector(6 downto 0);
    signal fim  : boolean := false;
begin

clk <= not clk after T_CLK/2 when not fim else '0';

uut: entity work.top_zona3
    generic map ( G_TICK_DIV => 10, G_DIAG_MS => 20,
                  G_FILTRO_TOQ => 20, G_FILTRO_OPT => 3, G_FILTRO_BTN => 5,
                  G_HOLD_TOQ_MS => 30, G_HOLD_OPT_MS => 30,
                  G_TRAV_TOQ_MS => 500, G_TRAV_OPT_MS => 200,
                  G_INVERTE_TOQ => false, G_INVERTE_OPT => true,
                  G_DISP_BITS => 4 )
    port map ( clk => clk, seg => seg, en_z3 => en_z3, teste => teste,
               forca_toq => forca_toq, forca_opt => forca_opt, falha_inj => falha_inj,
               tcorr_sel => tcorr_sel, btnC => btnC, btnU => btnU,
               toq => toq, opt => opt, al_z3 => al_z3, deg_z3 => deg_z3,
               led => led, an => an, seg7 => seg7, dp => dp );

process
    variable n_erros : natural := 0;
    procedure confere(nome : string; cond : boolean) is
    begin
        if cond then
            report "OK    : " & nome severity note;
        else
            report "ERRO  : " & nome severity error;
            n_erros := n_erros + 1;
        end if;
    end procedure;
begin
    -- reset pelo btnC
    btnC <= '1'; wait for 200 ns; btnC <= '0'; wait for 200 ns;
    confere("reset: ISOLADA (LD8) e DEG (LD7)", led(8) = '1' and deg_z3 = '1');
    confere("feixe alinhado: LD2 apagado (inversao do receptor ok)", led(2) = '0');

    -- habilita a zona e espera o diagnostico (20 "ms")
    en_z3 <= '1'; wait for 500 ns;
    confere("MONITORA (LD9), diagnostico em andamento", led(9) = '1' and led(6) = '0');
    wait for 25 * T_MS;
    confere("diagnostico concluido (LD6)", led(6) = '1');
    seg <= '1'; wait for 200 ns;
    confere("armada: VIGIA (LD10)", led(10) = '1' and al_z3 = '0');

    -- glitch de 1 ciclo no feixe deve ser ignorado
    opt <= '0'; wait for T_CLK; opt <= '1'; wait for 1 us;
    confere("glitch de 10 ns no feixe ignorado", led(10) = '1' and al_z3 = '0');

    -- feixe cortado por 100 ns: AL imediato, B esticado
    opt <= '0'; wait for 100 ns; opt <= '1'; wait for 200 ns;
    confere("feixe cortado: CONFIRMA (LD11), AL_Z3=1", led(11) = '1' and al_z3 = '1' and deg_z3 = '0');
    wait for 1 us;
    confere("B qualificado esticado (LD4) apos o corte", led(4) = '1');

    -- toque dentro de Tcorr com B ainda esticado -> AB = 11
    toq <= '1'; wait for 600 ns;
    confere("toque no prazo: AL_NORMAL (LD12), DEG=0", led(12) = '1' and al_z3 = '1' and deg_z3 = '0');
    toq <= '0';

    -- desarme
    seg <= '0'; wait for 200 ns;
    confere("desarme: MONITORA, AL_Z3=0", led(9) = '1' and al_z3 = '0');

    -- rearme (espera o estiramento acabar: arme so e aceito com A = B = 0)
    -- e so o toque (feixe intacto) -> AL_DEG apos Tcorr
    wait for 40 * T_MS;
    seg <= '1'; wait for 200 ns;
    confere("rearme aceito apos A e B voltarem a 0: VIGIA", led(10) = '1');
    toq <= '1'; wait for 400 ns; toq <= '0';
    wait for 120 * T_MS;
    confere("so toque por mais de Tcorr: AL_DEG (LD13), DEG=1", led(13) = '1' and al_z3 = '1' and deg_z3 = '1');

    -- desarme: DEG retido; btnU reconhece
    seg <= '0'; wait for 40 * T_MS;
    confere("desarme: AL=0 e DEG retido", al_z3 = '0' and deg_z3 = '1');
    btnU <= '1'; wait for 300 ns; btnU <= '0'; wait for 200 ns;
    confere("btnU (reconhecimento): DEG=0", deg_z3 = '0');

    -- receptor desconectado (pino em '0' pelo PULLDOWN) por mais de 200 "ms" -> F
    opt <= '0'; wait for 210 * T_MS;
    confere("receptor desconectado: F (LD5) e DEG", led(5) = '1' and deg_z3 = '1');
    opt <= '1'; wait for 40 * T_MS;
    confere("receptor religado: F se desfaz", led(5) = '0' and deg_z3 = '0');

    -- toque travado em '1' por mais de 500 "ms" -> F
    toq <= '1'; wait for 510 * T_MS;
    confere("toque travado: F (LD5) e DEG", led(5) = '1' and deg_z3 = '1');
    toq <= '0'; wait for 40 * T_MS;
    confere("toque solto: F se desfaz", led(5) = '0');

    -- modo TESTE: forca so o feixe (SW4 + SW6) com a zona armada
    seg <= '1'; wait for 200 ns;
    confere("armada de novo: VIGIA", led(10) = '1');
    teste <= '1'; forca_opt <= '1'; wait for 200 ns;
    confere("TESTE somente optico: CONFIRMA, AL=1, DEG=0", led(11) = '1' and al_z3 = '1' and deg_z3 = '0');
    forca_toq <= '1'; wait for 200 ns;
    confere("TESTE optico + toque no prazo: AL_NORMAL", led(12) = '1');
    forca_toq <= '0'; forca_opt <= '0';

    -- falha injetada (SW7) com evidencia: AL_DEG sem esperar Tcorr
    seg <= '0'; wait for 200 ns; seg <= '1'; wait for 200 ns;
    falha_inj <= '1'; forca_toq <= '1'; wait for 200 ns;
    confere("F injetada + evidencia: AL_DEG imediato", led(13) = '1' and deg_z3 = '1');
    falha_inj <= '0'; forca_toq <= '0'; teste <= '0';

    -- isolamento (SW3 = 0) durante o alarme
    en_z3 <= '0'; wait for 200 ns;
    confere("EN=0: ISOLADA, AL=0, DEG=1", led(8) = '1' and al_z3 = '0' and deg_z3 = '1');

    -- display: digito 1 (an = 1101) mostra "3" (gfedcba = 1001111, ativo em 0)
    wait until an = "1101" for 2 us;
    wait for 20 ns;
    confere("display: digito da zona mostra 3", an = "1101" and seg7 = "0110000");

    report "FIM DA SIMULACAO - erros = " & integer'image(n_erros) severity note;
    fim <= true;
    wait;
end process;

end sim;