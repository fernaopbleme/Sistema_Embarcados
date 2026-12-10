-- Testbench: a ESP32 da ponte conversando com o top_g4 (o project_G4 inteiro, tempos curtos).
-- G_V2 = false: mef_central original (so relata). G_V2 = true: versao 2 (confere tudo).
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity tb_ponte is
    Generic ( G_V2 : boolean := true );
end tb_ponte;

architecture tb of tb_ponte is
    constant T   : time := 10 ns;
    constant MS  : time := 100 * T;                -- 1 tick = "1 ms" na simulacao
    signal clk : std_logic := '0';
    signal rst : std_logic := '1';
    signal fim : boolean := false;
    signal en_zonas : std_logic_vector(3 downto 0) := "0000";
    signal zona_sel, atraso_sel : std_logic_vector(1 downto 0) := "00";
    signal teste_in, forca_a_in, forca_b_in, falha_inj_in, tcorr_sel : std_logic := '0';
    signal btn_arm, btn_ack : std_logic := '0';
    signal pir, vib, mic, reed, toq, echo : std_logic := '0';
    signal forca : std_logic := '1';              -- sensor de forca solto (modulo invertido: D0 alto)
    signal opt : std_logic := '0';                -- laser chegando no receptor (feixe inteiro: LDR em 0 V)
    signal trig, sir, cm1, cm2 : std_logic;
    signal led_al, led_deg : std_logic_vector(3 downto 0);
    signal arm_req, dis_req, hb, ack : std_logic := '0';
    signal cmd_ack, cmd_ok, rst_en, req, armada, disparo, modo_deg : std_logic;
    signal dados : std_logic_vector(3 downto 0);
    signal seg7 : std_logic_vector(6 downto 0);
    signal an : std_logic_vector(3 downto 0);
    signal dp : std_logic;
    -- o que a ESP aprendeu pela varredura
    type t_vet is array (0 to 3) of std_logic;
    signal z_al, z_deg : t_vet := (others => 'U');
    signal varreduras : natural := 0;
    signal erros : natural := 0;
begin
    clk <= not clk after T/2 when not fim;

    dut: entity work.top_g4
        generic map (G_TICK_DIV => 100, G_SIMULACAO => true)
        port map (sys_clock => clk, en_zonas => en_zonas, zona_sel => zona_sel, teste_in => teste_in,
                  forca_a_in => forca_a_in, forca_b_in => forca_b_in, falha_inj_in => falha_inj_in,
                  tcorr_sel => tcorr_sel, atraso_sel => atraso_sel,
                  btn_arm_toggle => btn_arm, rst => rst, btn_ack => btn_ack,
                  led_al => led_al, led_deg => led_deg, sirene => sir,
                  contramedida_1 => cm1, contramedida_2 => cm2, seg7 => seg7, dp => dp, an => an,
                  pir => pir, vib => vib, mic => mic, reed => reed, toq => toq, opt => opt,
                  forca => forca, hc_echo => echo, hc_trig => trig,
                  esp_arm_req => arm_req, esp_disarm_req => dis_req, esp_heartbeat => hb,
                  esp_ack => ack, esp_modo_deg => modo_deg, esp_cmd_ack => cmd_ack,
                  esp_cmd_ok => cmd_ok, esp_rst_en => rst_en, esp_req => req, esp_dados => dados,
                  esp_armada => armada, esp_disparo => disparo);

    -- ESP: le o barramento de zonas (4 fases: REQ sobe, le, ACK sobe, REQ desce, ACK desce)
    esp_barramento: process
        variable n : integer;
    begin
        wait until req = '1';
        wait for 200 ns;
        case dados(3 downto 2) is
            when "00" => n := 0; when "01" => n := 1; when "10" => n := 2; when others => n := 3;
        end case;
        z_al(n) <= dados(1); z_deg(n) <= dados(0);
        varreduras <= varreduras + 1;
        ack <= '1';
        wait until req = '0' for 50 * MS;
        ack <= '0';
    end process;

    principal: process
        variable ok : std_logic;
        variable respondeu : boolean;

        procedure confere(cond : boolean; msg : string) is
        begin
            if cond then
                report "ok   " & msg;
            elsif G_V2 then
                report "ERRO " & msg severity error;
                erros <= erros + 1;
            else
                report "(v1) " & msg & " -> NAO" severity note;
            end if;
        end procedure;

        -- a ESP manda um comando: sobe as linhas, espera CMD_ACK, le CMD_OK, solta
        procedure comando(a, d : std_logic; nome : string) is
        begin
            arm_req <= a; dis_req <= d;
            wait until cmd_ack = '1' for 20 * MS;
            respondeu := cmd_ack = '1';
            ok := cmd_ok;
            wait for 1 * MS;
            arm_req <= '0'; dis_req <= '0';
            wait until cmd_ack = '0' for 20 * MS;
            wait for 2 * MS;
            report "comando " & nome & ": " & boolean'image(respondeu) & " ok=" & std_logic'image(ok);
        end procedure;

        procedure espera_varredura is
            variable v : natural;
        begin
            v := varreduras;
            wait until varreduras >= v + 5 for 2000 * MS;
        end procedure;
    begin
        wait for 20 * T;
        rst <= '0';
        wait for 20 * MS;

        report "--- 1. todas as zonas desligadas (chaves SW0..3 = 0)";
        espera_varredura;
        confere(z_deg(0) = '1' and z_deg(3) = '1', "barramento mostra zona desligada com DEG = 1");
        comando('1', '0', "ARMAR");
        confere(respondeu and ok = '1' and armada = '1', "ARMAR aceito com as zonas desligadas");
        comando('0', '1', "DESARMAR");
        confere(armada = '0', "DESARMAR");

        report "--- 2. zonas 1, 2 e 3 ligadas, zona 4 desligada (sem ultrassonico)";
        en_zonas <= "0111";
        wait for 20 * MS;
        comando('1', '0', "ARMAR");
        confere(respondeu and ok = '1' and armada = '1', "ARMAR aceito com a zona 4 isolada");
        comando('1', '0', "ARMAR de novo");
        confere(ok = '1' and armada = '1', "ARMAR com a central ja armada responde ok");

        report "--- 3. alarme de verdade na zona 1 (PIR + vibracao), atraso 0";
        pir <= '1'; vib <= '1';
        wait for 10 * MS;
        pir <= '0'; vib <= '0';
        espera_varredura;
        confere(disparo = '1', "zona 1 com 2 sensores dispara a central");
        confere(z_al(0) = '1', "barramento mostra AL na zona 1");
        comando('1', '0', "ARMAR durante o disparo");
        confere(disparo = '1', "ARMAR durante o disparo nao desliga a sirene");
        comando('0', '1', "DESARMAR");
        confere(disparo = '0' and armada = '0', "DESARMAR apaga o disparo");

        report "--- 4. panico / IA: DISPARAR (as duas linhas juntas) com a central desarmada";
        comando('1', '1', "DISPARAR");
        confere(respondeu and ok = '1' and disparo = '1' and armada = '1', "DISPARAR liga sirene e contramedidas");
        confere(cm1 = '1' and cm2 = '1', "contramedidas 1 e 2 ligadas");
        comando('0', '1', "DESARMAR");
        confere(disparo = '0' and armada = '0', "DESARMAR depois do panico");

        report "--- 5. zona 1 degradada (so 1 sensor) e RECONHECER remoto";
        comando('1', '0', "ARMAR");
        pir <= '1';
        wait for 10 * MS;
        pir <= '0';
        wait for 20 * MS;                    -- passa o Tcorr de 100 ms? (tcorr_sel=0 -> 100 ticks)
        wait for 120 * MS;
        confere(led_al(0) = '1' and led_deg(0) = '1', "zona 1 em AL_DEG (so o PIR): LD0 e LD4 acesos");
        comando('0', '1', "DESARMAR");
        espera_varredura;
        confere(z_deg(0) = '1', "zona 1 continua com DEG retido depois de desarmar");
        comando('1', '0', "ARMAR com DEG retido");
        confere(ok = '0' and armada = '0', "ARMAR recusado com DEG retido na zona 1");
        comando('0', '1', "DESARMAR com a central desarmada (= RECONHECER)");
        espera_varredura;
        confere(z_deg(0) = '0', "RECONHECER remoto limpa o DEG retido");
        comando('1', '0', "ARMAR depois de reconhecer");
        confere(ok = '1' and armada = '1', "ARMAR aceito depois de reconhecer");
        comando('0', '1', "DESARMAR");

        report "--- 6. falha injetada na zona 2 bloqueia o arme";
        zona_sel <= "01"; falha_inj_in <= '1';
        wait for 5 * MS;
        comando('1', '0', "ARMAR com falha na zona 2");
        confere(respondeu and ok = '0' and armada = '0', "ARMAR recusado com zona habilitada em falha");
        falha_inj_in <= '0';

        report "--- 7. pulso curto (ruido) numa linha nao vira comando";
        arm_req <= '1'; wait for 300 ns; arm_req <= '0';
        wait for 10 * MS;
        confere(armada = '0' and cmd_ack = '0', "ruido de 300 ns ignorado");

        wait for 10 * MS;
        if G_V2 then
            report "FIM: " & integer'image(erros) & " erro(s)";
        else
            report "FIM da versao 1";
        end if;
        fim <= true;
        wait;
    end process;
end tb;
