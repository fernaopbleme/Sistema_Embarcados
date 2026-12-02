library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity mef_zona4 is
    Port (
        clk        : in  STD_LOGIC; -- Clock 100 MHz (Basys 3)
        reset      : in  STD_LOGIC; -- Reset sincrono ativo em '1'
        en_zona    : in  STD_LOGIC; -- 1 = Zona 4 habilitada, 0 = Isolada
        armada     : in  STD_LOGIC; -- 1 = Central armada, 0 = Desarmada
        sensor_F   : in  STD_LOGIC; -- F: FSR402 (D0 do modulo comparador)
        hc_echo    : in  STD_LOGIC; -- U: ECHO do HC-SR04 (apos divisor 1k/2k)
        hc_trig    : out STD_LOGIC; -- U: TRIG do HC-SR04
        AL_out     : out STD_LOGIC; -- Saida de alarme da Zona 4 (vai para z4)
        DEG_out    : out STD_LOGIC; -- Saida de modo degradado
        F_tratado  : out STD_LOGIC; -- LED debug: Forca/Pressao detectada
        U_tratado  : out STD_LOGIC  -- LED debug: Objeto proximo no Ultrassonico (~10 cm)
    );
end mef_zona4;

architecture Behavioral of mef_zona4 is

    -- Constantes para clock de 100 MHz
    constant C_DEBOUNCE_F   : integer := 2_000_000;   -- 20 ms debounce FSR402
    constant C_CICLO_60MS   : integer := 6_000_000;   -- 60 ms entre disparos TRIG
    constant C_PULSO_10US   : integer := 1_000;       -- 10 us largura do TRIG
    -- Faixa: ~2 cm (12.000 ciclos) ate ~10 cm (58.000 ciclos)
    constant C_MIN_ECHO     : integer := 12_000;      -- Ignora acoplamento inicial < 2 cm
    constant C_LIMITE_ECHO  : integer := 58_000;      -- ~10 cm (10 * 58 us = 580 us)
    constant C_JANELA_1S    : integer := 100_000_000; -- 1 segundo para confirmacao cruzada

    -- Sincronizadores de entrada
    signal f_sync1, f_sync2 : STD_LOGIC := '0';
    signal e_sync1, e_sync2 : STD_LOGIC := '0';

    -- Condicionamento F (FSR402)
    signal cnt_deb_f   : integer range 0 to C_DEBOUNCE_F := 0;
    signal s_f_estavel : STD_LOGIC := '0';

    -- Driver e medicao U (HC-SR04)
    signal cnt_trig    : integer range 0 to C_CICLO_60MS := 0;
    signal cnt_echo    : integer range 0 to C_CICLO_60MS := 0;
    signal echo_prev   : STD_LOGIC := '0';
    signal u_hits      : integer range 0 to 2 := 0;
    signal s_u_detect  : STD_LOGIC := '0';

    -- Estados da MEF da Zona 4
    type t_estado is (
        S_DESARMADA,
        S_MONITORANDO,
        S_AGUARDA_U,
        S_AGUARDA_F,
        S_ALARME,
        S_DEGRADADO
    );
    signal estado_atual : t_estado := S_DESARMADA;
    signal cnt_janela   : integer range 0 to C_JANELA_1S := 0;

begin

    -- 1. Condicionamento do FSR402 (F) e Driver do Ultrassonico HC-SR04 (U)
    process(clk)
    begin
        if rising_edge(clk) then
            if reset = '1' then
                f_sync1     <= '0';
                f_sync2     <= '0';
                e_sync1     <= '0';
                e_sync2     <= '0';
                cnt_deb_f   <= 0;
                s_f_estavel <= '0';
                cnt_trig    <= 0;
                cnt_echo    <= 0;
                echo_prev   <= '0';
                u_hits      <= 0;
                s_u_detect  <= '0';
                hc_trig     <= '0';
            else
                -- Sincronizacao de 2 estagios
                f_sync1 <= sensor_F;
                f_sync2 <= f_sync1;
                e_sync1 <= hc_echo;
                e_sync2 <= e_sync1;

                -- Debounce de 20 ms para o FSR402
                if f_sync2 /= s_f_estavel then
                    if cnt_deb_f < C_DEBOUNCE_F then
                        cnt_deb_f <= cnt_deb_f + 1;
                    else
                        s_f_estavel <= f_sync2;
                        cnt_deb_f   <= 0;
                    end if;
                else
                    cnt_deb_f <= 0;
                end if;

                -- Geracao do pulso TRIG de 10 us a cada 60 ms
                if cnt_trig < C_CICLO_60MS - 1 then
                    cnt_trig <= cnt_trig + 1;
                else
                    cnt_trig <= 0;
                end if;

                if cnt_trig < C_PULSO_10US then
                    hc_trig <= '1';
                else
                    hc_trig <= '0';
                end if;

                -- Medicao da largura do pulso ECHO com confirmacao de 2 leituras seguidas
                echo_prev <= e_sync2;
                if e_sync2 = '1' then
                    if cnt_echo < C_CICLO_60MS - 1 then
                        cnt_echo <= cnt_echo + 1;
                    end if;
                elsif echo_prev = '1' and e_sync2 = '0' then
                    if cnt_echo > C_MIN_ECHO and cnt_echo < C_LIMITE_ECHO then
                        if u_hits < 2 then
                            u_hits <= u_hits + 1;
                        end if;
                    else
                        u_hits <= 0;
                    end if;
                    cnt_echo <= 0;
                else
                    cnt_echo <= 0;
                end if;

                if u_hits = 2 then
                    s_u_detect <= '1';
                else
                    s_u_detect <= '0';
                end if;
            end if;
        end if;
    end process;

    F_tratado <= s_f_estavel;
    U_tratado <= s_u_detect;

    -- 2. Maquina de Estados Finitos (Verificacao cruzada F + U)
    process(clk)
    begin
        if rising_edge(clk) then
            if reset = '1' or armada = '0' or en_zona = '0' then
                estado_atual <= S_DESARMADA;
                cnt_janela   <= 0;
            else
                case estado_atual is
                    when S_DESARMADA =>
                        cnt_janela <= 0;
                        if armada = '1' and en_zona = '1' then
                            estado_atual <= S_MONITORANDO;
                        end if;

                    when S_MONITORANDO =>
                        cnt_janela <= 0;
                        if s_f_estavel = '1' and s_u_detect = '1' then
                            estado_atual <= S_ALARME;
                        elsif s_f_estavel = '1' then
                            estado_atual <= S_AGUARDA_U;
                        elsif s_u_detect = '1' then
                            estado_atual <= S_AGUARDA_F;
                        end if;

                    when S_AGUARDA_U =>
                        if s_u_detect = '1' then
                            estado_atual <= S_ALARME;
                        elsif cnt_janela < C_JANELA_1S then
                            cnt_janela <= cnt_janela + 1;
                        else
                            estado_atual <= S_DEGRADADO;
                        end if;

                    when S_AGUARDA_F =>
                        if s_f_estavel = '1' then
                            estado_atual <= S_ALARME;
                        elsif cnt_janela < C_JANELA_1S then
                            cnt_janela <= cnt_janela + 1;
                        else
                            estado_atual <= S_DEGRADADO;
                        end if;

                    when S_ALARME =>
                        estado_atual <= S_ALARME;

                    when S_DEGRADADO =>
                        if s_f_estavel = '1' and s_u_detect = '1' then
                            estado_atual <= S_ALARME;
                        end if;
                end case;
            end if;
        end if;
    end process;

    AL_out  <= '1' when estado_atual = S_ALARME    else '0';
    DEG_out <= '1' when estado_atual = S_DEGRADADO else '0';

end Behavioral;