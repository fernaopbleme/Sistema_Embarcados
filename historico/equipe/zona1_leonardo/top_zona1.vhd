----------------------------------------------------------------------------------
-- Projeto Final de Sistemas Embarcados - Grupo G4
-- Modulo:      top_zona1   (Set as Top para o teste isolado da Zona 1)
-- Placa:       Basys 3 (xc7a35tcpg236-1), clk de 100 MHz no pino W5
-- Chaves:  SW0 seg (armar)   SW3 en_z1   SW4 teste   SW5 forca_pir
--          SW6 forca_vib     SW7 falha_inj   SW9..SW8 tcorr_sel
-- Botoes:  btnC = reset      btnU = ack (reconhece DEG retido)
-- LEDs:    LD1 PIR cru   LD2 SW-420 cru   LD3 A qualificado   LD4 B qualificado
--          LD5 F   LD6 diagnostico OK   LD7 DEG_Z1
--          LD8..LD13 estado one-hot (ISOLADA..AL_DEG)   LD14 AL_Z1
-- Pmod JA: JA7 pir (entrada)  JA8 vib (entrada)
--          JA9 al_z1 (saida p/ ESP32)  JA10 deg_z1 (saida p/ ESP32)
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity top_zona1 is
    Generic ( G_TICK_DIV    : positive := 100_000;   -- 1 ms a 100 MHz
              G_DIAG_MS     : natural  := 30_000;
              G_FILTRO_PIR  : natural  := 2_000_000;
              G_FILTRO_VIB  : natural  := 10_000;
              G_FILTRO_BTN  : natural  := 2_000_000;
              G_HOLD_VIB_MS : natural  := 1_000;
              G_TRAV_PIR_MS : natural  := 60_000;
              G_TRAV_VIB_MS : natural  := 10_000;
              G_INVERTE_VIB : boolean  := false );
    Port ( clk       : in  STD_LOGIC;
           seg       : in  STD_LOGIC;                      -- SW0
           en_z1     : in  STD_LOGIC;                      -- SW3
           teste     : in  STD_LOGIC;                      -- SW4
           forca_pir : in  STD_LOGIC;                      -- SW5
           forca_vib : in  STD_LOGIC;                      -- SW6
           falha_inj : in  STD_LOGIC;                      -- SW7
           tcorr_sel : in  STD_LOGIC_VECTOR(1 downto 0);   -- SW9..SW8
           btnC      : in  STD_LOGIC;                      -- reset
           btnU      : in  STD_LOGIC;                      -- reconhecimento
           pir       : in  STD_LOGIC;                      -- JA7
           vib       : in  STD_LOGIC;                      -- JA8
           al_z1     : out STD_LOGIC;                      -- JA9
           deg_z1    : out STD_LOGIC;                      -- JA10
           led       : out STD_LOGIC_VECTOR(14 downto 1);
           an        : out STD_LOGIC_VECTOR(3 downto 0);
           seg7      : out STD_LOGIC_VECTOR(6 downto 0);
           dp        : out STD_LOGIC );
end top_zona1;

architecture Behavioral of top_zona1 is

component tick_1ms is
    Generic ( G_DIVISOR : positive );
    Port ( clk, rst : in STD_LOGIC; tick : out STD_LOGIC );
end component;

component condiciona_sensor is
    Generic ( G_FILTRO_CICLOS : natural;
              G_HOLD_MS       : natural;
              G_TRAVADO_MS    : natural;
              G_INVERTE       : boolean );
    Port ( clk, rst, tick_ms, entrada : in STD_LOGIC;
           sinc, filtrado, qualificado, travado : out STD_LOGIC );
end component;

component zona1 is
    Generic ( G_DIAG_MS, G_FILTRO_PIR, G_FILTRO_VIB, G_HOLD_VIB_MS,
              G_TRAV_PIR_MS, G_TRAV_VIB_MS : natural;
              G_INVERTE_VIB : boolean );
    Port ( clk, rst, tick_ms, pir, vib, seg, en_z1, teste,
           forca_pir, forca_vib, falha_inj, ack : in STD_LOGIC;
           tcorr_sel : in  STD_LOGIC_VECTOR(1 downto 0);
           al_z1, deg_z1, armada_z1, diag_ok, f_z1,
           pir_sinc, vib_sinc, pir_q, vib_q : out STD_LOGIC;
           ea_z1     : out STD_LOGIC_VECTOR(2 downto 0) );
end component;

component Display is
    Port ( clk, armada, al, deg, teste : in STD_LOGIC;
           ea   : in  STD_LOGIC_VECTOR(2 downto 0);
           an   : out STD_LOGIC_VECTOR(3 downto 0);
           seg7 : out STD_LOGIC_VECTOR(6 downto 0);
           dp   : out STD_LOGIC );
end component;

    signal r1, r2, rst          : std_logic := '1';
    signal tick                 : std_logic;
    signal btnU_f, btnU_ant     : std_logic := '0';
    signal ack                  : std_logic := '0';
    signal al_i, deg_i, arm_i   : std_logic;
    signal diag_i, f_i          : std_logic;
    signal pir_s, vib_s, pir_q, vib_q : std_logic;
    signal ea                   : std_logic_vector(2 downto 0);
    signal sw_a, sw_b           : std_logic_vector(7 downto 0) := (others => '0');
    attribute ASYNC_REG : string;
    attribute ASYNC_REG of sw_a : signal is "TRUE";
    attribute ASYNC_REG of sw_b : signal is "TRUE";
begin

-- sincronizador das chaves: sw_b(0)=seg 1=en_z1 2=teste 3=forca_pir
-- 4=forca_vib 5=falha_inj 7..6=tcorr_sel
process(clk)
begin
    if rising_edge(clk) then
        sw_a <= tcorr_sel & falha_inj & forca_vib & forca_pir & teste & en_z1 & seg;
        sw_b <= sw_a;
    end if;
end process;

-- reset sincrono pelo btnC (2 flip-flops)
process(clk)
begin
    if rising_edge(clk) then
        r1  <= btnC;
        r2  <= r1;
        rst <= r2;
    end if;
end process;

base_tempo: tick_1ms
    generic map ( G_DIVISOR => G_TICK_DIV )
    port map ( clk => clk, rst => rst, tick => tick );

-- debounce do btnU e deteccao de borda -> pulso 'ack' de 1 ciclo
deb_btnU: condiciona_sensor
    generic map ( G_FILTRO_CICLOS => G_FILTRO_BTN, G_HOLD_MS => 0,
                  G_TRAVADO_MS => 0, G_INVERTE => false )
    port map ( clk => clk, rst => rst, tick_ms => tick, entrada => btnU,
               sinc => open, filtrado => btnU_f, qualificado => open, travado => open );

process(clk)
begin
    if rising_edge(clk) then
        btnU_ant <= btnU_f;
        ack      <= btnU_f and not btnU_ant;
    end if;
end process;

z1: zona1
    generic map ( G_DIAG_MS     => G_DIAG_MS,
                  G_FILTRO_PIR  => G_FILTRO_PIR,
                  G_FILTRO_VIB  => G_FILTRO_VIB,
                  G_HOLD_VIB_MS => G_HOLD_VIB_MS,
                  G_TRAV_PIR_MS => G_TRAV_PIR_MS,
                  G_TRAV_VIB_MS => G_TRAV_VIB_MS,
                  G_INVERTE_VIB => G_INVERTE_VIB )
    port map ( clk => clk, rst => rst, tick_ms => tick,
               pir => pir, vib => vib, seg => sw_b(0), en_z1 => sw_b(1),
               teste => sw_b(2), forca_pir => sw_b(3), forca_vib => sw_b(4),
               falha_inj => sw_b(5), ack => ack, tcorr_sel => sw_b(7 downto 6),
               al_z1 => al_i, deg_z1 => deg_i, armada_z1 => arm_i,
               diag_ok => diag_i, f_z1 => f_i,
               pir_sinc => pir_s, vib_sinc => vib_s,
               pir_q => pir_q, vib_q => vib_q, ea_z1 => ea );

disp: Display
    port map ( clk => clk, armada => arm_i, al => al_i, deg => deg_i,
               teste => sw_b(2), ea => ea, an => an, seg7 => seg7, dp => dp );

al_z1  <= al_i;
deg_z1 <= deg_i;

led(1)  <= pir_s;
led(2)  <= vib_s;
led(3)  <= pir_q;
led(4)  <= vib_q;
led(5)  <= f_i;
led(6)  <= diag_i;
led(7)  <= deg_i;
led(8)  <= '1' when ea = "000" else '0';   -- ISOLADA
led(9)  <= '1' when ea = "001" else '0';   -- MONITORA
led(10) <= '1' when ea = "010" else '0';   -- VIGIA
led(11) <= '1' when ea = "011" else '0';   -- CONFIRMA
led(12) <= '1' when ea = "100" else '0';   -- AL_NORMAL
led(13) <= '1' when ea = "101" else '0';   -- AL_DEG
led(14) <= al_i;

end Behavioral;