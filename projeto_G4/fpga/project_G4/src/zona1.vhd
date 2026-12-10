----------------------------------------------------------------------------------
-- Projeto Final de Sistemas Embarcados - Grupo G4
-- Modulo:      zona1 (comodo noroeste)
-- Sensores:    A = PIR HC-SR501 (calor em movimento), pino JA1
--              B = vibracao SW-420 (impacto na porta), pino JA2
--
-- Estrutura (igual nas zonas 1, 2 e 3):
--
--   pir --> [condiciona_sensor] --pir_qi--+                      +--> al_z1  (alarme)
--                                         +-> sa --+             |
--   vib --> [condiciona_sensor] --vib_qi--+-> sb --+--> [mef_zona] --> deg_z1 (degradado)
--                                                  |             +--> ea_z1  (estado, p/ display)
--   pir_trav, vib_trav, falha_inj (SW9) ----> f ---+
--
-- Modo teste (SW6 com esta zona selecionada): as chaves SW7 e SW8 (forca_a e
-- forca_b) entram no lugar dos sensores. Serve para testar a maquina de estados
-- sem mexer nos sensores.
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
           tick_ms   : in  STD_LOGIC;                      -- pulso de 1 ms
           pir       : in  STD_LOGIC;                      -- sensor A (JA1)
           vib       : in  STD_LOGIC;                      -- sensor B (JA2)
           seg       : in  STD_LOGIC;                      -- central armada
           en_z1     : in  STD_LOGIC;                      -- chave SW0
           teste     : in  STD_LOGIC;                      -- modo teste para esta zona
           forca_a   : in  STD_LOGIC;                      -- SW7: sensor A simulado
           forca_b   : in  STD_LOGIC;                      -- SW8: sensor B simulado
           falha_inj : in  STD_LOGIC;                      -- SW9: injeta falha
           ack       : in  STD_LOGIC;                      -- reconhecer (BTNL / remoto)
           tcorr_sel : in  STD_LOGIC;                      -- SW10: 0 = 100 ms, 1 = 3 s
           al_z1     : out STD_LOGIC;
           deg_z1    : out STD_LOGIC;
           ea_z1     : out STD_LOGIC_VECTOR(2 downto 0) );
end zona1;

architecture Behavioral of zona1 is
    -- Declaracoes dos blocos usados (iguais as entidades dos outros arquivos)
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

    signal pir_qi, vib_qi, pir_trav, vib_trav, sa, sb, f : std_logic;   -- _qi = qualificado, _trav = travado
    signal tcorr : std_logic_vector(13 downto 0);                       -- tempo de confirmacao em ms
begin
    -- PIR: filtro de 20 ms e sem estiramento (o proprio modulo segura a saida
    -- alta por alguns segundos, ajustavel no trimpot). Nunca invertido.
    cond_pir: condiciona_sensor
        generic map ( G_FILTRO_PIR, 0, G_TRAV_PIR_MS, false )
        port map ( clk, rst, tick_ms, pir, open, open, pir_qi, pir_trav );

    -- Vibracao: filtro curto (100 us) porque o pulso do SW-420 e rapido, e
    -- estiramento de 1 s para a maquina de estados enxergar a batida.
    cond_vib: condiciona_sensor
        generic map ( G_FILTRO_VIB, G_HOLD_VIB_MS, G_TRAV_VIB_MS, G_INVERTE_VIB )
        port map ( clk, rst, tick_ms, vib, open, open, vib_qi, vib_trav );

    -- Modo teste: chaves no lugar dos sensores
    sa <= forca_a when teste = '1' else pir_qi;
    sb <= forca_b when teste = '1' else vib_qi;
    -- Falha da zona: injetada pela chave ou qualquer sensor travado
    f  <= falha_inj or pir_trav or vib_trav;

    -- Tcorr escolhido pela SW10
    tcorr <= std_logic_vector(to_unsigned(3000, 14)) when tcorr_sel = '1' else
             std_logic_vector(to_unsigned(100,  14));

    -- Maquina de estados da zona (saidas armada e diag_ok nao usadas aqui)
    mef: mef_zona
        generic map ( G_DIAG_MS => G_DIAG_MS )
        port map ( clk, rst, tick_ms, en_z1, seg, sa, sb, f, ack, tcorr,
                   al_z1, deg_z1, open, open, ea_z1 );
end Behavioral;
