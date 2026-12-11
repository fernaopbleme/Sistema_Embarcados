----------------------------------------------------------------------------------
-- Company: 
-- Engineer: 
-- 
-- Create Date: 01.12.2026 19:48:40
-- Design Name: 
-- Module Name: top_zona2 - Behavioral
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

entity top_zona2 is
    Port (
        -- Clock e Reset da Basys 3
        clk       : in  STD_LOGIC;                      -- Pino W5 (100 MHz)
        reset     : in  STD_LOGIC;                      -- Botao ou chave de reset

        -- Chaves de configuracao e controle
        armada    : in  STD_LOGIC;                      -- Chave: 1 = Central Armada, 0 = Desarmada
        en_zona   : in  STD_LOGIC;                      -- Chave: 1 = Zona 2 Habilitada, 0 = Isolada
        seg       : in  STD_LOGIC;                      -- Chave de modo/seguranca
        ajuste    : in  STD_LOGIC_VECTOR (1 downto 0);  -- 2 chaves para ajuste do temporizador

        -- Entradas fisicas dos sensores (Pmod JA)
        sensor_M  : in  STD_LOGIC;                      -- Microfone KY-038 (D0)
        sensor_R  : in  STD_LOGIC;                      -- Reed Switch (com pull-up)

        -- Saidas para LEDs de depuracao e atuadores
        AL_out    : out STD_LOGIC;                      -- LED: Alarme disparado na Zona 2
        DEG_out   : out STD_LOGIC;                      -- LED: Zona 2 em modo degradado (falha de sensor)
        M_tratado : out STD_LOGIC;                      -- LED: Pulso tratado do microfone
        R_tratado : out STD_LOGIC;                      -- LED: Nivel tratado do Reed Switch
        alarme    : out STD_LOGIC;                      -- LED / Sirene geral da unidade_controle
        esp32     : out STD_LOGIC;                      -- Pino de notificacao para o ESP32

        -- Saida do Display de 7 segmentos
        an        : out STD_LOGIC_VECTOR (3 downto 0)   -- Anodos dos digitos da Basys 3
    );
end top_zona2;

architecture Structural of top_zona2 is

    -- Sinais internos de interligacao entre os blocos
    signal s_AL_z2   : STD_LOGIC;
    signal s_dtemp   : STD_LOGIC;
    signal s_stemp   : STD_LOGIC;

    -- Declaracao dos componentes existentes no projeto
    component mef_zona2 is
        Port (
            clk       : in  STD_LOGIC;
            reset     : in  STD_LOGIC;
            en_zona   : in  STD_LOGIC;
            armada    : in  STD_LOGIC;
            sensor_M  : in  STD_LOGIC;
            sensor_R  : in  STD_LOGIC;
            AL_out    : out STD_LOGIC;
            DEG_out   : out STD_LOGIC;
            M_tratado : out STD_LOGIC;
            R_tratado : out STD_LOGIC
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

    -- Instancia da MEF da Zona 2 (Microfone + Reed Switch)
    U_ZONA2 : mef_zona2
        port map (
            clk       => clk,
            reset     => reset,
            en_zona   => en_zona,
            armada    => armada,
            sensor_M  => sensor_M,
            sensor_R  => sensor_R,
            AL_out    => s_AL_z2,
            DEG_out   => DEG_out,
            M_tratado => M_tratado,
            R_tratado => R_tratado
        );

    -- Encaminha o alarme da Zona 2 tambem para o LED externo AL_out
    AL_out <= s_AL_z2;

    -- Instancia da Unidade de Controle Central (Z1, Z3 e Z4 aterradas em '0')
    U_CONTROLE : unidade_controle
        port map (
            clk    => clk,
            stemp  => s_stemp,
            z1     => '0',
            z2     => s_AL_z2,
            z3     => '0',
            z4     => '0',
            seg    => seg,
            dtemp  => s_dtemp,
            alarme => alarme,
            esp32  => esp32
        );

    -- Instancia do Temporizador de atraso
    U_TEMP : temporizador
        port map (
            clk    => clk,
            dtemp  => s_dtemp,
            seg    => seg,
            ajuste => ajuste,
            stemp  => s_stemp
        );

    -- Instancia do controlador de anodos do Display
    U_DISPLAY : Display
        port map (
            an => an
        );

end Structural;
