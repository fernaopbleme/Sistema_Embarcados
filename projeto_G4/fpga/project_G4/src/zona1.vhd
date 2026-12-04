----------------------------------------------------------------------------------
-- Company: 
-- Engineer: 
-- 
-- Create Date: 02.12.2026 22:26:58
-- Design Name: 
-- Module Name: zona1 - Behavioral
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

entity zona1 is
    Generic ( G_DIAG_MS        : natural := 30_000;     -- aquecimento do PIR
              G_FILTRO_PIR     : natural := 2_000_000;  -- 20 ms
              G_FILTRO_VIB     : natural := 10_000;     -- 100 us
              G_HOLD_VIB_MS    : natural := 1_000;      -- estica pulsos do SW-420 por 1 s
              G_TRAV_PIR_MS    : natural := 60_000;     -- PIR travado por 60 s = falha
              G_TRAV_VIB_MS    : natural := 10_000;     -- SW-420 travado por 10 s = falha
              G_INVERTE_VIB    : boolean := false );
    Port ( clk       : in  STD_LOGIC;
           rst       : in  STD_LOGIC;
           tick_ms   : in  STD_LOGIC;
           pir       : in  STD_LOGIC;
           vib       : in  STD_LOGIC;
           seg       : in  STD_LOGIC;
           en_z1     : in  STD_LOGIC;
           teste     : in  STD_LOGIC;
           forca_a   : in  STD_LOGIC;
           forca_b   : in  STD_LOGIC;
           falha_inj : in  STD_LOGIC;
           ack       : in  STD_LOGIC;
           tcorr_sel : in  STD_LOGIC;
           al_z1     : out STD_LOGIC;
           deg_z1    : out STD_LOGIC;
           ea_z1     : out STD_LOGIC_VECTOR(2 downto 0) );
end zona1;

architecture Behavioral of zona1 is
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

    signal pir_qi, vib_qi, pir_trav, vib_trav, sa, sb, f : std_logic;
    signal tcorr : std_logic_vector(13 downto 0);
begin
    cond_pir: condiciona_sensor
        generic map ( G_FILTRO_PIR, 0, G_TRAV_PIR_MS, false )
        port map ( clk, rst, tick_ms, pir, open, open, pir_qi, pir_trav );

    cond_vib: condiciona_sensor
        generic map ( G_FILTRO_VIB, G_HOLD_VIB_MS, G_TRAV_VIB_MS, G_INVERTE_VIB )
        port map ( clk, rst, tick_ms, vib, open, open, vib_qi, vib_trav );

    sa <= forca_a when teste = '1' else pir_qi;
    sb <= forca_b when teste = '1' else vib_qi;
    f  <= falha_inj or pir_trav or vib_trav;

    tcorr <= std_logic_vector(to_unsigned(3000, 14)) when tcorr_sel = '1' else
             std_logic_vector(to_unsigned(100,  14));

    mef: mef_zona
        generic map ( G_DIAG_MS => G_DIAG_MS )
        port map ( clk, rst, tick_ms, en_z1, seg, sa, sb, f, ack, tcorr,
                   al_z1, deg_z1, open, open, ea_z1 );
end Behavioral;