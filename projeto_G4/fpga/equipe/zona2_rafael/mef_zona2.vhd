----------------------------------------------------------------------------------
-- Company: 
-- Engineer: 
-- 
-- Create Date: 01.12.2026 20:09:49
-- Design Name: 
-- Module Name: mef_zona2 - Behavioral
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


library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity mef_zona2 is
    Port (
        clk       : in  STD_LOGIC; -- Clock 100 MHz (Basys 3)
        reset     : in  STD_LOGIC; -- Reset sincrono ativo em '1'
        en_zona   : in  STD_LOGIC; -- 1 = Zona habilitada, 0 = Isolada
        armada    : in  STD_LOGIC; -- 1 = Central armada, 0 = Desarmada
        sensor_M  : in  STD_LOGIC; -- Microfone KY-038 (D0)
        sensor_R  : in  STD_LOGIC; -- Reed Switch (0 = fechado/ima perto, 1 = aberto)
        AL_out    : out STD_LOGIC; -- Saida de alarme da Zona 2
        DEG_out   : out STD_LOGIC; -- Saida de modo degradado (falha/disparo unico)
        M_tratado : out STD_LOGIC; -- Sinal tratado do microfone (LED debug)
        R_tratado : out STD_LOGIC  -- Sinal tratado do Reed Switch (LED debug)
    );
end mef_zona2;

architecture Behavioral of mef_zona2 is

    -- Constantes de temporizacao para 100 MHz
    constant C_DEBOUNCE_R : integer := 2_000_000;   -- 20 ms debounce Reed Switch
    constant C_PULSO_M    : integer := 50_000_000;  -- 500 ms esticador de pulso KY-038
    constant C_JANELA_1S  : integer := 100_000_000; -- 1 segundo para confirmacao cruzada

    -- Sincronizadores de entrada (evita metaestabilidade)
    signal r_sync1, r_sync2 : STD_LOGIC := '0';
    signal m_sync1, m_sync2 : STD_LOGIC := '0';

    -- Sinais de condicionamento
    signal cnt_deb_r   : integer range 0 to C_DEBOUNCE_R := 0;
    signal s_r_estavel : STD_LOGIC := '0';

    signal cnt_pulso_m : integer range 0 to C_PULSO_M := 0;
    signal s_m_esticado: STD_LOGIC := '0';

    -- Estados da MEF da Zona 2
    type t_estado is (
        S_DESARMADA,
        S_MONITORANDO,
        S_AGUARDA_R,
        S_AGUARDA_M,
        S_ALARME,
        S_DEGRADADO
    );
    signal estado_atual : t_estado := S_DESARMADA;
    signal cnt_janela   : integer range 0 to C_JANELA_1S := 0;

begin

    -- 1. Sincronizacao de 2 estagios + Condicionamento dos sensores
    process(clk)
    begin
        if rising_edge(clk) then
            if reset = '1' then
                r_sync1      <= '0';
                r_sync2      <= '0';
                m_sync1      <= '0';
                m_sync2      <= '0';
                cnt_deb_r    <= 0;
                s_r_estavel  <= '0';
                cnt_pulso_m  <= 0;
                s_m_esticado <= '0';
            else
                -- Flip-flops sincronizadores
                r_sync1 <= sensor_R;
                r_sync2 <= r_sync1;
                m_sync1 <= sensor_M;
                m_sync2 <= m_sync1;

                -- Debounce de 20 ms para o Reed Switch
                if r_sync2 /= s_r_estavel then
                    if cnt_deb_r < C_DEBOUNCE_R then
                        cnt_deb_r <= cnt_deb_r + 1;
                    else
                        s_r_estavel <= r_sync2;
                        cnt_deb_r   <= 0;
                    end if;
                else
                    cnt_deb_r <= 0;
                end if;

                -- Esticador de pulso de 500 ms para o microfone KY-038
                if m_sync2 = '1' then
                    s_m_esticado <= '1';
                    cnt_pulso_m  <= C_PULSO_M;
                elsif cnt_pulso_m > 0 then
                    cnt_pulso_m  <= cnt_pulso_m - 1;
                    s_m_esticado <= '1';
                else
                    s_m_esticado <= '0';
                end if;
            end if;
        end if;
    end process;

    M_tratado <= s_m_esticado;
    R_tratado <= s_r_estavel;

    -- 2. Maquina de Estados Finitos (Logica de dupla verificacao da Zona 2)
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
                        if s_m_esticado = '1' and s_r_estavel = '1' then
                            estado_atual <= S_ALARME;
                        elsif s_m_esticado = '1' then
                            estado_atual <= S_AGUARDA_R;
                        elsif s_r_estavel = '1' then
                            estado_atual <= S_AGUARDA_M;
                        end if;

                    when S_AGUARDA_R =>
                        if s_r_estavel = '1' then
                            estado_atual <= S_ALARME;
                        elsif cnt_janela < C_JANELA_1S then
                            cnt_janela <= cnt_janela + 1;
                        else
                            estado_atual <= S_DEGRADADO;
                        end if;

                    when S_AGUARDA_M =>
                        if s_m_esticado = '1' then
                            estado_atual <= S_ALARME;
                        elsif cnt_janela < C_JANELA_1S then
                            cnt_janela <= cnt_janela + 1;
                        else
                            estado_atual <= S_DEGRADADO;
                        end if;

                    when S_ALARME =>
                        -- Mantem alarme travado ate reset ou desarme
                        estado_atual <= S_ALARME;

                    when S_DEGRADADO =>
                        -- Se o segundo sensor disparar depois, eleva para alarme real
                        if s_m_esticado = '1' and s_r_estavel = '1' then
                            estado_atual <= S_ALARME;
                        end if;
                end case;
            end if;
        end if;
    end process;

    -- 3. Saidas combinacionais da MEF
    AL_out  <= '1' when estado_atual = S_ALARME    else '0';
    DEG_out <= '1' when estado_atual = S_DEGRADADO else '0';

end Behavioral;