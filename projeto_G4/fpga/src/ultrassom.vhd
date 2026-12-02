----------------------------------------------------------------------------------
-- Projeto Final de Sistemas Embarcados - Grupo G4
-- Modulo:      ultrassom
-- Autor:       Rafael Ohara (driver do HC-SR04 dentro de fpga/equipe/zona4_rafael/mef_zona4.vhd)
-- G4 (integracao, Fernao): o driver foi tirado da mef_zona4 e virou um bloco
--   proprio, sem mudar a logica, para a Zona 4 usar a mef_zona comum.
--   As constantes viraram generics (o testbench usa tempos menores).
--
-- Funcionamento:
--   * TRIG: pulso de 10 us a cada 60 ms.
--   * ECHO: mede a largura do pulso em ciclos de 100 MHz (58 us por cm).
--   * perto = 1 quando 2 leituras seguidas ficam entre G_MIN_ECHO (~2 cm) e
--     G_LIMITE_ECHO (~10 cm). A confirmacao dupla evita disparo por eco falso.
--   ECHO do HC-SR04 e 5 V: use divisor 1k/2k antes do pino da Basys 3.
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity ultrassom is
    Generic ( G_CICLO     : integer := 6_000_000;   -- 60 ms entre disparos
              G_PULSO     : integer := 1_000;       -- 10 us de TRIG
              G_MIN_ECHO  : integer := 12_000;      -- ~2 cm
              G_LIMITE_ECHO : integer := 58_000 );  -- ~10 cm
    Port ( clk     : in  STD_LOGIC;
           rst     : in  STD_LOGIC;
           hc_echo : in  STD_LOGIC;
           hc_trig : out STD_LOGIC;
           perto   : out STD_LOGIC );
end ultrassom;

architecture Behavioral of ultrassom is
    signal e_sync1, e_sync2 : STD_LOGIC := '0';
    signal cnt_trig   : integer range 0 to G_CICLO := 0;
    signal cnt_echo   : integer range 0 to G_CICLO := 0;
    signal echo_prev  : STD_LOGIC := '0';
    signal u_hits     : integer range 0 to 2 := 0;
    signal s_u_detect : STD_LOGIC := '0';
begin

process(clk)
begin
    if rising_edge(clk) then
        if rst = '1' then
            e_sync1 <= '0'; e_sync2 <= '0';
            cnt_trig <= 0; cnt_echo <= 0; echo_prev <= '0';
            u_hits <= 0; s_u_detect <= '0'; hc_trig <= '0';
        else
            -- sincronizacao de 2 estagios
            e_sync1 <= hc_echo;
            e_sync2 <= e_sync1;

            -- pulso TRIG de 10 us a cada 60 ms
            if cnt_trig < G_CICLO - 1 then
                cnt_trig <= cnt_trig + 1;
            else
                cnt_trig <= 0;
            end if;
            if cnt_trig < G_PULSO then
                hc_trig <= '1';
            else
                hc_trig <= '0';
            end if;

            -- largura do ECHO, com confirmacao de 2 leituras seguidas
            echo_prev <= e_sync2;
            if e_sync2 = '1' then
                if cnt_echo < G_CICLO - 1 then
                    cnt_echo <= cnt_echo + 1;
                end if;
            elsif echo_prev = '1' and e_sync2 = '0' then
                if cnt_echo > G_MIN_ECHO and cnt_echo < G_LIMITE_ECHO then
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

perto <= s_u_detect;

end Behavioral;
