----------------------------------------------------------------------------------
-- Projeto Final de Sistemas Embarcados - Grupo G4
-- Modulo:      zona4 (comodo sudeste)
-- Sensores:    A = forca FSR402 + comparador LM393 (tapete da entrada), pino JB4
--              B = ultrassonico HC-SR04 (objeto a menos de ~10 cm),
--                  TRIG no JB1 e ECHO no JB8 (pelo divisor 1k / 2k: 5 V -> 3,3 V)
--
-- A forca usa o condiciona_sensor como as outras zonas. O modulo de forca e
-- invertido (D0 alto solto, baixo apertado): no top_g4.vhd, G_INVERTE_F => true.
--
-- O ultrassonico NAO passa pelo condiciona_sensor: a propria FPGA gera o pulso
-- de disparo e mede o tempo do eco, num processo proprio (abaixo).
--
-- Como o HC-SR04 mede distancia:
--   1. a FPGA manda um pulso de 10 us no TRIG;
--   2. o sensor emite o ultrassom e sobe o ECHO;
--   3. o ECHO fica em 1 pelo tempo de ida e volta do som:
--      distancia (cm) ~= tempo do eco (us) / 58.
--
--   TRIG : |-10us-|_________________________________________|-10us-|___  (a cada 60 ms)
--   ECHO : __________|------ largura = distancia ------|_______________
--
-- Deteccao: eco entre 12_000 e 58_000 ciclos (120 a 580 us, ~2 a 10 cm) em 2
-- medidas seguidas. Falha: 5 ciclos de 60 ms (300 ms) seguidos sem nenhum eco
-- (sensor desligado, fio solto ou queimado).
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity zona4 is
    Generic ( G_DIAG_MS      : natural := 2_000;      -- 2 s de diagnostico
              G_FILTRO_FORCA : natural := 2_000_000;  -- 20 ms
              G_HOLD_FORCA   : natural := 1_000;      -- estica o aperto por 1 s
              G_TRAV_FORCA   : natural := 30_000;     -- forca ativa por 30 s = falha
              G_INVERTE_F    : boolean := false );    -- true no top_g4 (modulo invertido)
    Port ( clk       : in  STD_LOGIC;
           rst       : in  STD_LOGIC;
           tick_ms   : in  STD_LOGIC;
           forca     : in  STD_LOGIC;                      -- sensor A (JB4)
           hc_echo   : in  STD_LOGIC;                      -- ECHO do HC-SR04 (JB8, apos o divisor)
           hc_trig   : out STD_LOGIC;                      -- TRIG do HC-SR04 (JB1)
           seg       : in  STD_LOGIC;                      -- central armada
           en_z4     : in  STD_LOGIC;                      -- chave SW3
           teste     : in  STD_LOGIC;
           forca_a   : in  STD_LOGIC;                      -- SW7 no modo teste
           forca_b   : in  STD_LOGIC;                      -- SW8 no modo teste
           falha_inj : in  STD_LOGIC;                      -- SW9
           ack       : in  STD_LOGIC;
           tcorr_sel : in  STD_LOGIC;                      -- SW10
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

    -- Tempos do ultrassonico, em ciclos de 10 ns
    constant C_CICLO_60MS  : integer := 6_000_000;   -- uma medida a cada 60 ms (recomendado pelo fabricante)
    constant C_PULSO_10US  : integer := 1_000;       -- largura do pulso de TRIG: 10 us
    constant C_MIN_ECHO    : integer := 12_000;      -- 120 us ~ 2 cm (abaixo disso e ruido)
    constant C_LIMITE_ECHO : integer := 58_000;      -- 580 us ~ 10 cm (limite da deteccao)

    signal f_qi, f_trav, e_sync1, e_sync2, echo_prev : std_logic := '0';  -- forca condicionada; sincronizador do ECHO
    signal cnt_trig, cnt_echo : integer range 0 to C_CICLO_60MS := 0;     -- posicao no ciclo de 60 ms; largura do eco
    signal u_hits : integer range 0 to 2 := 0;                            -- medidas seguidas dentro da faixa
    signal u_detect, ciclo_teve_echo, ult_falha_eco : std_logic := '0';   -- objeto perto; houve eco neste ciclo; falha
    signal ciclos_sem_echo : integer range 0 to 5 := 0;                   -- ciclos seguidos sem nenhum eco
    signal sa, sb, f : std_logic;
    signal tcorr : std_logic_vector(13 downto 0);
begin
    -- Sensor de forca (A): mesmo condicionamento das outras zonas
    cond_forca: condiciona_sensor
        generic map ( G_FILTRO_FORCA, G_HOLD_FORCA, G_TRAV_FORCA, G_INVERTE_F )
        port map ( clk, rst, tick_ms, forca, open, open, f_qi, f_trav );

    -- Ultrassonico (B): gera o TRIG, mede o ECHO e decide "objeto perto" e "falha"
    process(clk)
    begin
        if rising_edge(clk) then
            if rst = '1' then
                e_sync1 <= '0'; e_sync2 <= '0'; echo_prev <= '0';
                cnt_trig <= 0; cnt_echo <= 0; u_hits <= 0;
                u_detect <= '0'; ciclo_teve_echo <= '0';
                ciclos_sem_echo <= 0; ult_falha_eco <= '0'; hc_trig <= '0';
            else
                -- ECHO vem de fora (assincrono): sincronizador de 2 flip-flops
                e_sync1 <= hc_echo;
                e_sync2 <= e_sync1;

                -- Ciclo de 60 ms. No fim de cada ciclo, confere se houve eco;
                -- conta os ciclos seguidos sem eco (no maximo 5).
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

                -- TRIG: alto nos primeiros 10 us de cada ciclo de 60 ms
                if cnt_trig < C_PULSO_10US then hc_trig <= '1'; else hc_trig <= '0'; end if;

                -- Medida do eco: conta os ciclos com ECHO em 1. Na borda de
                -- descida (fim do eco), confere se a largura esta na faixa.
                echo_prev <= e_sync2;
                if e_sync2 = '1' then                                   -- eco em andamento
                    ciclo_teve_echo <= '1';
                    if cnt_echo < C_CICLO_60MS - 1 then cnt_echo <= cnt_echo + 1; end if;
                elsif echo_prev = '1' and e_sync2 = '0' then            -- eco acabou agora
                    if cnt_echo > C_MIN_ECHO and cnt_echo < C_LIMITE_ECHO then
                        if u_hits < 2 then u_hits <= u_hits + 1; end if;  -- objeto entre ~2 e 10 cm
                    else
                        u_hits <= 0;                                    -- longe (ou ruido): zera
                    end if;
                    cnt_echo <= 0;
                else
                    cnt_echo <= 0;
                end if;

                -- Detectado com 2 medidas seguidas na faixa (evita um eco isolado)
                if u_hits = 2 then u_detect <= '1'; else u_detect <= '0'; end if;
                -- Falha com 5 ciclos seguidos sem eco (~300 ms)
                if ciclos_sem_echo >= 5 then ult_falha_eco <= '1'; else ult_falha_eco <= '0'; end if;
            end if;
        end if;
    end process;

    -- Modo teste: chaves no lugar dos sensores
    sa <= forca_a when teste = '1' else f_qi;
    sb <= forca_b when teste = '1' else u_detect;
    -- Falha: injetada, forca travada ou ultrassonico sem eco
    f  <= falha_inj or f_trav or ult_falha_eco;

    -- Tcorr pela SW10: 3 s ou 100 ms
    tcorr <= std_logic_vector(to_unsigned(3000, 14)) when tcorr_sel = '1' else
             std_logic_vector(to_unsigned(100,  14));

    mef: mef_zona
        generic map ( G_DIAG_MS => G_DIAG_MS )
        port map ( clk, rst, tick_ms, en_z4, seg, sa, sb, f, ack, tcorr,
                   al_z4, deg_z4, open, open, ea_z4 );
end Behavioral;
