----------------------------------------------------------------------------------
-- Company: 
-- Engineer: 
-- 
-- Create Date: 01.12.2026 21:12:19
-- Design Name: 
-- Module Name: top_zona4 - Behavioral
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

entity top_zona4 is
    Port (
        clk       : in  STD_LOGIC;
        reset     : in  STD_LOGIC;
        armada    : in  STD_LOGIC;
        en_zona   : in  STD_LOGIC;
        seg       : in  STD_LOGIC;
        ajuste    : in  STD_LOGIC_VECTOR (1 downto 0);
        sensor_F  : in  STD_LOGIC;
        hc_echo   : in  STD_LOGIC;
        hc_trig   : out STD_LOGIC;
        AL_out    : out STD_LOGIC;
        DEG_out   : out STD_LOGIC;
        F_tratado : out STD_LOGIC;
        U_tratado : out STD_LOGIC;
        alarme    : out STD_LOGIC;
        esp32     : out STD_LOGIC;
        an        : out STD_LOGIC_VECTOR (3 downto 0)
    );
end top_zona4;

architecture Structural of top_zona4 is

    signal s_AL_z4 : STD_LOGIC;
    signal s_dtemp : STD_LOGIC;
    signal s_stemp : STD_LOGIC;

    component mef_zona4 is
        Port (
            clk       : in  STD_LOGIC;
            reset     : in  STD_LOGIC;
            en_zona   : in  STD_LOGIC;
            armada    : in  STD_LOGIC;
            sensor_F  : in  STD_LOGIC;
            hc_echo   : in  STD_LOGIC;
            hc_trig   : out STD_LOGIC;
            AL_out    : out STD_LOGIC;
            DEG_out   : out STD_LOGIC;
            F_tratado : out STD_LOGIC;
            U_tratado : out STD_LOGIC
        );
    end component;

    component unidade_controle is
        Port (
            clk    : in  STD_LOGIC;
            stemp  : in  STD_LOGIC;
            z1     : in  STD_LOGIC;
            z2     : in  STD_LOGIC;
            z3     : in  STD_LOGIC;
            z4     : in  STD_LOGIC;
            seg    : in  STD_LOGIC;
            dtemp  : out STD_LOGIC;
            alarme : out STD_LOGIC;
            esp32  : out STD_LOGIC
        );
    end component;

    component temporizador is
        Port (
            clk    : in  STD_LOGIC;
            dtemp  : in  STD_LOGIC;
            seg    : in  STD_LOGIC;
            ajuste : in  STD_LOGIC_VECTOR (1 downto 0);
            stemp  : out STD_LOGIC
        );
    end component;

    component Display is
        Port (
            an : out STD_LOGIC_VECTOR (3 downto 0)
        );
    end component;

begin

    U_ZONA4 : mef_zona4
        port map (
            clk       => clk,
            reset     => reset,
            en_zona   => en_zona,
            armada    => armada,
            sensor_F  => sensor_F,
            hc_echo   => hc_echo,
            hc_trig   => hc_trig,
            AL_out    => s_AL_z4,
            DEG_out   => DEG_out,
            F_tratado => F_tratado,
            U_tratado => U_tratado
        );

    AL_out <= s_AL_z4;

    U_CONTROLE : unidade_controle
        port map (
            clk    => clk,
            stemp  => s_stemp,
            z1     => '0',
            z2     => '0',
            z3     => '0',
            z4     => s_AL_z4,
            seg    => seg,
            dtemp  => s_dtemp,
            alarme => alarme,
            esp32  => esp32
        );

    U_TEMP : temporizador
        port map (
            clk    => clk,
            dtemp  => s_dtemp,
            seg    => seg,
            ajuste => ajuste,
            stemp  => s_stemp
        );

    U_DISPLAY : Display
        port map (
            an => an
        );

end Structural;