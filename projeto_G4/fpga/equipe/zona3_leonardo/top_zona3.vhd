----------------------------------------------------------------------------------
-- Projeto Final de Sistemas Embarcados - Grupo G4
-- Modulo:      top_zona3   (Set as Top para o teste isolado da Zona 3)
-- Placa:       Basys 3 (xc7a35tcpg236-1), clk de 100 MHz no pino W5
-- Descricao:   Liga a Zona 3 (TTP223 + barreira optica no Pmod JC, fileira
--              de baixo) aos LEDs, chaves, botoes e display da Basys 3.
--              Mesmo layout de chaves/LEDs do top_zona1, para o roteiro de
--              teste ser igual. SW0, SW1, SW2, SW12..SW15, LD0, LD15 e o
--              Pmod JA ficam livres para a central do professor e a Zona 1.
--
-- Chaves:  SW0 seg (armar)   SW3 en_z3   SW4 teste   SW5 forca_toq
--          SW6 forca_opt     SW7 falha_inj   SW9..SW8 tcorr_sel
-- Botoes:  btnC = reset      btnU = ack (reconhece DEG retido)
-- LEDs:    LD1 toque cru   LD2 feixe cortado cru   LD3 A qualificado
--          LD4 B qualificado   LD5 F   LD6 diagnostico OK   LD7 DEG_Z3
--          LD8..LD13 estado one-hot (ISOLADA..AL_DEG)   LD14 AL_Z3
-- Pmod JC: JC7 toq (entrada)  JC8 opt (entrada)
--          JC9 al_z3 (saida p/ ESP32)  JC10 deg_z3 (saida p/ ESP32)
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity top_zona3 is
    Generic ( G_TICK_DIV    : positive := 100_000;   -- 1 ms a 100 MHz
              G_DIAG_MS     : natural  := 3_000;
              G_FILTRO_TOQ  : natural  := 2_000_000;
              G_FILTRO_OPT  : natural  := 100_000;
              G_FILTRO_BTN  : natural  := 2_000_000;
              G_HOLD_TOQ_MS : natural  := 1_000;
              G_HOLD_OPT_MS : natural  := 1_000;
              G_TRAV_TOQ_MS : natural  := 30_000;
              G_TRAV_OPT_MS : natural  := 10_000;
              G_INVERTE_TOQ : boolean  := false;
              G_INVERTE_OPT : boolean  := true;
              G_DISP_BITS   : positive := 18 );      -- varredura do display
    Port ( clk       : in  STD_LOGIC;
           -- chaves
           seg       : in  STD_LOGIC;                      -- SW0
           en_z3     : in  STD_LOGIC;                      -- SW3
           teste     : in  STD_LOGIC;                      -- SW4
           forca_toq : in  STD_LOGIC;                      -- SW5
           forca_opt : in  STD_LOGIC;                      -- SW6
           falha_inj : in  STD_LOGIC;                      -- SW7
           tcorr_sel : in  STD_LOGIC_VECTOR(1 downto 0);   -- SW9..SW8
           -- botoes
           btnC      : in  STD_LOGIC;                      -- reset
           btnU      : in  STD_LOGIC;                      -- reconhecimento
           -- sensores no Pmod JC
           toq       : in  STD_LOGIC;                      -- JC7
           opt       : in  STD_LOGIC;                      -- JC8
           -- saidas para a ESP32 no Pmod JC
           al_z3     : out STD_LOGIC;                      -- JC9
           deg_z3    : out STD_LOGIC;                      -- JC10
           -- indicacao
           led       : out STD_LOGIC_VECTOR(14 downto 1);
           an        : out STD_LOGIC_VECTOR(3 downto 0);
           seg7      : out STD_LOGIC_VECTOR(6 downto 0);
           dp        : out STD_LOGIC );
end top_zona3;

architecture Behavioral of top_zona3 is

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

component zona3 is
    Generic ( G_DIAG_MS, G_FILTRO_TOQ, G_FILTRO_OPT, G_HOLD_TOQ_MS, G_HOLD_OPT_MS,
              G_TRAV_TOQ_MS, G_TRAV_OPT_MS : natural;
              G_INVERTE_TOQ, G_INVERTE_OPT : boolean );
    Port ( clk, rst, tick_ms, toq, opt, seg, en_z3, teste,
           forca_toq, forca_opt, falha_inj, ack : in STD_LOGIC;
           tcorr_sel : in  STD_LOGIC_VECTOR(1 downto 0);
           al_z3, deg_z3, armada_z3, diag_ok, f_z3,
           toq_sinc, opt_sinc, toq_q, opt_q : out STD_LOGIC;
           ea_z3     : out STD_LOGIC_VECTOR(2 downto 0) );
end component;

component Display is
    Generic ( G_ZONA : natural; G_REF_BITS : positive );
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
    signal toq_s, opt_s, toq_q, opt_q : std_logic;
    signal ea                   : std_logic_vector(2 downto 0);
    -- chaves sincronizadas (2 flip-flops)
    signal sw_a, sw_b           : std_logic_vector(7 downto 0) := (others => '0');
    attribute ASYNC_REG : string;
    attribute ASYNC_REG of sw_a : signal is "TRUE";
    attribute ASYNC_REG of sw_b : signal is "TRUE";
begin

-- sincronizador das chaves: sw_b(0)=seg 1=en_z3 2=teste 3=forca_toq
-- 4=forca_opt 5=falha_inj 7..6=tcorr_sel
process(clk)
begin
    if rising_edge(clk) then
        sw_a <= tcorr_sel & falha_inj & forca_opt & forca_toq & teste & en_z3 & seg;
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

z3: zona3
    generic map ( G_DIAG_MS     => G_DIAG_MS,
                  G_FILTRO_TOQ  => G_FILTRO_TOQ,
                  G_FILTRO_OPT  => G_FILTRO_OPT,
                  G_HOLD_TOQ_MS => G_HOLD_TOQ_MS,
                  G_HOLD_OPT_MS => G_HOLD_OPT_MS,
                  G_TRAV_TOQ_MS => G_TRAV_TOQ_MS,
                  G_TRAV_OPT_MS => G_TRAV_OPT_MS,
                  G_INVERTE_TOQ => G_INVERTE_TOQ,
                  G_INVERTE_OPT => G_INVERTE_OPT )
    port map ( clk => clk, rst => rst, tick_ms => tick,
               toq => toq, opt => opt, seg => sw_b(0), en_z3 => sw_b(1),
               teste => sw_b(2), forca_toq => sw_b(3), forca_opt => sw_b(4),
               falha_inj => sw_b(5), ack => ack, tcorr_sel => sw_b(7 downto 6),
               al_z3 => al_i, deg_z3 => deg_i, armada_z3 => arm_i,
               diag_ok => diag_i, f_z3 => f_i,
               toq_sinc => toq_s, opt_sinc => opt_s,
               toq_q => toq_q, opt_q => opt_q, ea_z3 => ea );

disp: Display
    generic map ( G_ZONA => 3, G_REF_BITS => G_DISP_BITS )
    port map ( clk => clk, armada => arm_i, al => al_i, deg => deg_i,
               teste => sw_b(2), ea => ea, an => an, seg7 => seg7, dp => dp );

-- saidas para a ESP32
al_z3  <= al_i;
deg_z3 <= deg_i;

-- LEDs
led(1)  <= toq_s;                            -- toque (apos sincronizador)
led(2)  <= opt_s;                            -- feixe cortado (ja com inversao)
led(3)  <= toq_q;
led(4)  <= opt_q;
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