----------------------------------------------------------------------------------
-- Projeto Final de Sistemas Embarcados - Grupo G4
-- Testbench:   tb_mef_zona  (Simulation Only)
-- Descricao:   Verifica a MEF da zona com os ensaios do enunciado
--              (slides 13, 14, 15 e 33). Para a simulacao ser rapida,
--              tick_ms = '1' em todo ciclo: 1 "ms" = 1 ciclo de 10 ns.
--              G_DIAG_MS = 20 e Tcorr = 10.
--              Cada verificacao usa assert; no fim aparece no Tcl Console:
--              "FIM DA SIMULACAO - erros = 0".
--              No Vivado: Run All (ou run 10 us).
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity tb_mef_zona is
end tb_mef_zona;

architecture sim of tb_mef_zona is
    constant T_CLK : time := 10 ns;
    constant TCORR : natural := 10;

    signal clk     : std_logic := '0';
    signal rst     : std_logic := '1';
    signal tick_ms : std_logic := '1';
    signal en, seg, sa, sb, f, ack : std_logic := '0';
    signal tcorr_ms : std_logic_vector(13 downto 0) := std_logic_vector(to_unsigned(TCORR, 14));
    signal al, deg, armada, diag_ok : std_logic;
    signal eao     : std_logic_vector(2 downto 0);
    signal fim     : boolean := false;
    signal erros   : natural := 0;

    constant ISOLADA   : std_logic_vector(2 downto 0) := "000";
    constant MONITORA  : std_logic_vector(2 downto 0) := "001";
    constant VIGIA     : std_logic_vector(2 downto 0) := "010";
    constant CONFIRMA  : std_logic_vector(2 downto 0) := "011";
    constant AL_NORMAL : std_logic_vector(2 downto 0) := "100";
    constant AL_DEG    : std_logic_vector(2 downto 0) := "101";
begin

clk <= not clk after T_CLK/2 when not fim else '0';

uut: entity work.mef_zona
    generic map ( G_DIAG_MS => 20 )
    port map ( clk => clk, rst => rst, tick_ms => tick_ms, en => en, seg => seg,
               sa => sa, sb => sb, f => f, ack => ack, tcorr_ms => tcorr_ms,
               al => al, deg => deg, armada => armada, diag_ok => diag_ok, eao => eao );

estimulos: process
    variable n_erros : natural := 0;

    procedure ciclos(n : natural) is
    begin
        for i in 1 to n loop
            wait until rising_edge(clk);
        end loop;
        wait for 1 ns;   -- le as saidas logo depois da borda
    end procedure;

    procedure confere(nome : string; e_esp : std_logic_vector(2 downto 0);
                      al_esp, deg_esp : std_logic) is
    begin
        if eao = e_esp and al = al_esp and deg = deg_esp then
            report "OK    : " & nome severity note;
        else
            report "ERRO  : " & nome & " (estado/AL/DEG diferentes do esperado)" severity error;
            n_erros := n_erros + 1;
        end if;
    end procedure;

    -- desarma, reconhece o DEG e arma de novo (volta a VIGIA)
    procedure rearma is
    begin
        sa <= '0'; sb <= '0'; f <= '0';
        seg <= '0'; ciclos(2);
        ack <= '1'; ciclos(1); ack <= '0';
        seg <= '1'; ciclos(2);
    end procedure;
begin
    -- 1) reset -> ISOLADA (AL=0, DEG=1)
    rst <= '1'; ciclos(3); rst <= '0'; ciclos(1);
    confere("reset: ISOLADA", ISOLADA, '0', '1');

    -- 2) EN=1 -> MONITORA; arme antes do fim do diagnostico e recusado
    en <= '1'; ciclos(2);
    confere("EN=1: MONITORA", MONITORA, '0', '0');
    seg <= '1'; ciclos(5);
    confere("arme durante diagnostico: continua MONITORA", MONITORA, '0', '0');

    -- 3) arme recusado com sensor ativo; aceito quando A=B=0
    sa <= '1'; ciclos(25);
    confere("diagnostico ok, mas A=1: arme recusado", MONITORA, '0', '0');
    sa <= '0'; ciclos(2);
    confere("arme aceito: VIGIA", VIGIA, '0', '0');

    -- 4) Somente PIR (AB=10): AL imediato, DEG so apos Tcorr
    sa <= '1'; ciclos(1);
    confere("somente PIR: CONFIRMA, AL imediato", CONFIRMA, '1', '0');
    sa <= '0'; ciclos(TCORR - 2);
    confere("somente PIR: antes de Tcorr, DEG=0", CONFIRMA, '1', '0');
    ciclos(3);
    confere("somente PIR: apos Tcorr -> AL_DEG", AL_DEG, '1', '1');

    -- 5) desarme: AL cai, DEG fica retido ate reconhecimento
    seg <= '0'; ciclos(2);
    confere("desarme apos AL_DEG: AL=0, DEG retido", MONITORA, '0', '1');
    ack <= '1'; ciclos(1); ack <= '0'; ciclos(1);
    confere("reconhecimento com teste valido: DEG=0", MONITORA, '0', '0');
    seg <= '1'; ciclos(2);
    confere("rearme: VIGIA", VIGIA, '0', '0');

    -- 6) Somente vibracao (AB=01)
    sb <= '1'; ciclos(1);
    confere("somente SW-420: CONFIRMA", CONFIRMA, '1', '0');
    ciclos(TCORR + 2);
    confere("somente SW-420: apos Tcorr -> AL_DEG", AL_DEG, '1', '1');
    rearma;

    -- 7) Confirmacao antes do prazo: AB=10 e depois 11
    sa <= '1'; ciclos(1);
    ciclos(TCORR / 2);
    sb <= '1'; ciclos(1);
    confere("confirmacao no prazo: AL_NORMAL, DEG=0", AL_NORMAL, '1', '0');
    sa <= '0'; sb <= '0'; ciclos(TCORR * 2);
    confere("AL_NORMAL retido ate desarme", AL_NORMAL, '1', '0');
    rearma;

    -- 8) AB=11 direto em VIGIA
    sa <= '1'; sb <= '1'; ciclos(1);
    confere("AB=11 em VIGIA: AL_NORMAL", AL_NORMAL, '1', '0');
    rearma;

    -- 9) 11 exatamente no limite (t = Tcorr): 11 tem prioridade
    sa <= '1';
    wait until rising_edge(clk);           -- borda que entra em CONFIRMA (t=0)
    for i in 1 to TCORR loop               -- t chega a TCORR
        wait until rising_edge(clk);
    end loop;
    wait for 1 ns;
    sb <= '1';                              -- presente na borda em que t = Tcorr
    ciclos(1);
    confere("AB=11 no limite: AL_NORMAL (prioridade)", AL_NORMAL, '1', '0');
    rearma;

    -- 10) 11 depois do limite: DEG retido
    sa <= '1'; ciclos(1);
    ciclos(TCORR + 1);
    sb <= '1'; ciclos(1);
    confere("AB=11 apos Tcorr: permanece AL_DEG", AL_DEG, '1', '1');
    rearma;

    -- 11) 01 -> 10 -> 00 nao reinicia t
    sb <= '1'; ciclos(1);
    ciclos(4); sb <= '0'; sa <= '1';        -- 01 -> 10
    ciclos(3); sa <= '0';                   -- 10 -> 00
    ciclos(TCORR - 7 + 1);
    confere("01->10->00: t nao reiniciou, AL_DEG no prazo original", AL_DEG, '1', '1');
    rearma;

    -- 12) F=1 sem evidencia: AL=0, DEG=1 (aviso de manutencao)
    f <= '1'; ciclos(2);
    confere("F=1 sem evidencia: VIGIA, DEG=1", VIGIA, '0', '1');

    -- 13) F=1 com evidencia: AL_DEG sem esperar Tcorr
    sb <= '1'; ciclos(1);
    confere("F=1 e evidencia: AL_DEG imediato", AL_DEG, '1', '1');
    rearma;

    -- 14) F=1 durante CONFIRMA: AL_DEG sem esperar
    sa <= '1'; ciclos(2);
    f <= '1'; ciclos(1);
    confere("F=1 em CONFIRMA: AL_DEG", AL_DEG, '1', '1');

    -- 15) reconhecimento recusado enquanto F=1
    seg <= '0'; ciclos(2);
    sa <= '0'; ack <= '1'; ciclos(1); ack <= '0'; ciclos(1);
    confere("ack com F=1: DEG continua", MONITORA, '0', '1');
    rearma;

    -- 16) isolamento (EN=0) durante alarme
    sa <= '1'; ciclos(2);
    en <= '0'; ciclos(1);
    confere("EN=0: ISOLADA, AL=0, DEG=1", ISOLADA, '0', '1');
    sa <= '0'; seg <= '0'; en <= '1'; ciclos(2);
    confere("reconexao: MONITORA refaz diagnostico", MONITORA, '0', '0');
    if diag_ok = '1' then
        report "ERRO  : diagnostico deveria ter reiniciado" severity error;
        n_erros := n_erros + 1;
    else
        report "OK    : diagnostico reiniciado apos isolamento" severity note;
    end if;

    erros <= n_erros;
    report "FIM DA SIMULACAO - erros = " & integer'image(n_erros) severity note;
    fim <= true;
    wait;
end process;

end sim;