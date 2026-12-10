----------------------------------------------------------------------------------
-- Projeto Final de Sistemas Embarcados - Grupo G4
-- Modulo:      zona2 (comodo nordeste)
-- Sensores:    A = microfone KY-038, saida digital D0 (som alto), pino JC1
--              B = reed + ima (porta aberta), pino JC10
--
-- Mesma estrutura da zona1: um condiciona_sensor por sensor + uma mef_zona.
-- O reed fecha o contato para o GND quando o ima esta perto (porta fechada).
-- O pino JC10 tem pull-up interno (no .xdc): porta fechada = 0, porta aberta = 1.
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity zona2 is
    Generic ( G_DIAG_MS        : natural := 2_000;      -- 2 s de diagnostico
              G_FILTRO_MIC     : natural := 10_000;     -- 100 us (palma e um pulso curto)
              G_FILTRO_REED    : natural := 2_000_000;  -- 20 ms (elimina repique do contato)
              G_HOLD_MIC_MS    : natural := 500;        -- estica o som por 0,5 s
              G_HOLD_REED_MS   : natural := 500;
              G_TRAV_MIC_MS    : natural := 10_000;     -- microfone ativo por 10 s = falha
              G_TRAV_REED_MS   : natural := 30_000;     -- porta aberta por 30 s com a central desarmada = falha
              G_INVERTE_MIC    : boolean := false;
              G_INVERTE_REED   : boolean := false );
    Port ( clk       : in  STD_LOGIC;
           rst       : in  STD_LOGIC;
           tick_ms   : in  STD_LOGIC;
           mic       : in  STD_LOGIC;                      -- sensor A (JC1)
           reed      : in  STD_LOGIC;                      -- sensor B (JC10)
           seg       : in  STD_LOGIC;                      -- central armada
           en_z2     : in  STD_LOGIC;                      -- chave SW1
           teste     : in  STD_LOGIC;
           forca_a   : in  STD_LOGIC;                      -- SW7 no modo teste
           forca_b   : in  STD_LOGIC;                      -- SW8 no modo teste
           falha_inj : in  STD_LOGIC;                      -- SW9
           ack       : in  STD_LOGIC;
           tcorr_sel : in  STD_LOGIC;                      -- SW10
           al_z2     : out STD_LOGIC;
           deg_z2    : out STD_LOGIC;
           ea_z2     : out STD_LOGIC_VECTOR(2 downto 0) );
end zona2;

architecture Behavioral of zona2 is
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

    signal mic_qi, reed_qi, mic_trav, reed_trav, sa, sb, f : std_logic;
    signal tcorr : std_logic_vector(13 downto 0);
begin
    -- Condicionamento do microfone (sensor A)
    cond_mic: condiciona_sensor
        generic map ( G_FILTRO_MIC, G_HOLD_MIC_MS, G_TRAV_MIC_MS, G_INVERTE_MIC )
        port map ( clk, rst, tick_ms, mic, open, open, mic_qi, mic_trav );

    -- Condicionamento do reed (sensor B)
    cond_reed: condiciona_sensor
        generic map ( G_FILTRO_REED, G_HOLD_REED_MS, G_TRAV_REED_MS, G_INVERTE_REED )
        port map ( clk, rst, tick_ms, reed, open, open, reed_qi, reed_trav );

    -- Modo teste: chaves no lugar dos sensores
    sa <= forca_a when teste = '1' else mic_qi;
    sb <= forca_b when teste = '1' else reed_qi;
    -- Falha: injetada ou sensor travado
    f  <= falha_inj or mic_trav or reed_trav;

    -- Tcorr pela SW10: 3 s ou 100 ms
    tcorr <= std_logic_vector(to_unsigned(3000, 14)) when tcorr_sel = '1' else
             std_logic_vector(to_unsigned(100,  14));

    mef: mef_zona
        generic map ( G_DIAG_MS => G_DIAG_MS )
        port map ( clk, rst, tick_ms, en_z2, seg, sa, sb, f, ack, tcorr,
                   al_z2, deg_z2, open, open, ea_z2 );
end Behavioral;
