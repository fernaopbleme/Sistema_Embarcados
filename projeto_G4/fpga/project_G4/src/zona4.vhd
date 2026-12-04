library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity zona4 is
    Generic ( G_DIAG_MS      : natural := 2_000;
              G_FILTRO_FORCA : natural := 2_000_000;  -- 20 ms
              G_HOLD_FORCA   : natural := 1_000;
              G_TRAV_FORCA   : natural := 30_000;
              G_INVERTE_F    : boolean := false );
    Port ( clk       : in  STD_LOGIC;
           rst       : in  STD_LOGIC;
           tick_ms   : in  STD_LOGIC;
           forca     : in  STD_LOGIC;
           hc_echo   : in  STD_LOGIC;
           hc_trig   : out STD_LOGIC;
           seg       : in  STD_LOGIC;
           en_z4     : in  STD_LOGIC;
           teste     : in  STD_LOGIC;
           forca_a   : in  STD_LOGIC;
           forca_b   : in  STD_LOGIC;
           falha_inj : in  STD_LOGIC;
           ack       : in  STD_LOGIC;
           tcorr_sel : in  STD_LOGIC;
           al_z4     : out STD_LOGIC;
           deg_z4    : out STD_LOGIC;
           ea_z4     : out STD_LOGIC_VECTOR(2 downto 0) );
end zona4;

architecture Behavioral of zona4 is
    component condiciona_sensor is
        Generic ( G_FILTRO_CICLOS, G_HOLD_MS, G_TRAVADO_MS : natural; G_INVERTE : boolean );
        Port ( clk, rst, tick_ms, entrada : in STD_LOGIC;
               sinc, filtrado, qualificado, travado : out STD_LOGIC );
    end component;

    component mef_zona is
        Generic ( G_DIAG_MS : natural );
        Port ( clk, rst, tick_ms, en, seg, sa, sb, f, ack : in STD_LOGIC;
               tcorr_ms : in STD_LOGIC_VECTOR(13 downto 0);
               al, deg, armada, diag_ok : out STD_LOGIC;
               eao : out STD_LOGIC_VECTOR(2 downto 0) );
    end component;

    constant C_CICLO_60MS  : integer := 6_000_000;
    constant C_PULSO_10US  : integer := 1_000;
    constant C_MIN_ECHO    : integer := 12_000;
    constant C_LIMITE_ECHO : integer := 58_000;

    signal f_qi, f_trav, e_sync1, e_sync2, echo_prev : std_logic := '0';
    signal cnt_trig, cnt_echo : integer range 0 to C_CICLO_60MS := 0;
    signal u_hits : integer range 0 to 2 := 0;
    signal u_detect, ciclo_teve_echo, ult_falha_eco : std_logic := '0';
    signal ciclos_sem_echo : integer range 0 to 5 := 0;
    signal sa, sb, f : std_logic;
    signal tcorr : std_logic_vector(13 downto 0);
begin
    cond_forca: condiciona_sensor
        generic map ( G_FILTRO_FORCA, G_HOLD_FORCA, G_TRAV_FORCA, G_INVERTE_F )
        port map ( clk, rst, tick_ms, forca, open, open, f_qi, f_trav );

    process(clk)
    begin
        if rising_edge(clk) then
            if rst = '1' then
                e_sync1 <= '0'; e_sync2 <= '0'; echo_prev <= '0';
                cnt_trig <= 0; cnt_echo <= 0; u_hits <= 0;
                u_detect <= '0'; ciclo_teve_echo <= '0';
                ciclos_sem_echo <= 0; ult_falha_eco <= '0'; hc_trig <= '0';
            else
                e_sync1 <= hc_echo;
                e_sync2 <= e_sync1;

                if cnt_trig < C_CICLO_60MS - 1 then
                    cnt_trig <= cnt_trig + 1;
                else
                    cnt_trig <= 0;
                    if ciclo_teve_echo = '0' then
                        if ciclos_sem_echo < 5 then
                            ciclos_sem_echo <= ciclos_sem_echo + 1;
                        end if;
                    else
                        ciclos_sem_echo <= 0;
                    end if;
                    ciclo_teve_echo <= '0';
                end if;

                if cnt_trig < C_PULSO_10US then hc_trig <= '1'; else hc_trig <= '0'; end if;

                echo_prev <= e_sync2;
                if e_sync2 = '1' then
                    ciclo_teve_echo <= '1';
                    if cnt_echo < C_CICLO_60MS - 1 then cnt_echo <= cnt_echo + 1; end if;
                elsif echo_prev = '1' and e_sync2 = '0' then
                    if cnt_echo > C_MIN_ECHO and cnt_echo < C_LIMITE_ECHO then
                        if u_hits < 2 then u_hits <= u_hits + 1; end if;
                    else
                        u_hits <= 0;
                    end if;
                    cnt_echo <= 0;
                else
                    cnt_echo <= 0;
                end if;

                if u_hits = 2 then u_detect <= '1'; else u_detect <= '0'; end if;
                if ciclos_sem_echo >= 5 then ult_falha_eco <= '1'; else ult_falha_eco <= '0'; end if;
            end if;
        end if;
    end process;

    sa <= forca_a when teste = '1' else f_qi;
    sb <= forca_b when teste = '1' else u_detect;
    f  <= falha_inj or f_trav or ult_falha_eco;

    tcorr <= std_logic_vector(to_unsigned(3000, 14)) when tcorr_sel = '1' else
             std_logic_vector(to_unsigned(100,  14));

    mef: mef_zona
        generic map ( G_DIAG_MS => G_DIAG_MS )
        port map ( clk, rst, tick_ms, en_z4, seg, sa, sb, f, ack, tcorr,
                   al_z4, deg_z4, open, open, ea_z4 );
end Behavioral;