----------------------------------------------------------------------------------
-- Projeto Final de Sistemas Embarcados - Grupo G4
-- Modulo:      condiciona_sensor
-- Descricao:   Transforma o sinal cru de um sensor em "entrada qualificada"
--              para a MEF da zona (enunciado: "debounce, amostra valida e
--              persistencia").
--
--   1) Sincronizador de 2 flip-flops (o sensor e assincrono ao clk).
--   2) Inversao opcional (G_INVERTE) para modulos com saida ativa em 0.
--   3) Filtro / debounce: o nivel so muda depois de ficar estavel por
--      G_FILTRO_CICLOS ciclos de clock (amostra valida).
--   4) Estiramento (persistencia): cada '1' filtrado mantem a saida em '1'
--      por mais G_HOLD_MS ms. Usado no SW-420, que gera pulsos curtos.
--   5) Detector de sensor travado em '1': se o sinal filtrado ficar em '1'
--      por G_TRAVADO_MS ms seguidos, 'travado' = '1' (vira F na MEF).
--      G_TRAVADO_MS = 0 desliga o detector.
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity condiciona_sensor is
    Generic ( G_FILTRO_CICLOS : natural := 2_000_000;  -- 20 ms a 100 MHz
              G_HOLD_MS       : natural := 0;          -- 0 = sem estiramento
              G_TRAVADO_MS    : natural := 0;          -- 0 = sem detector
              G_INVERTE       : boolean := false );
    Port ( clk         : in  STD_LOGIC;
           rst         : in  STD_LOGIC;
           tick_ms     : in  STD_LOGIC;
           entrada     : in  STD_LOGIC;    -- pino do sensor
           sinc        : out STD_LOGIC;    -- apos sincronizador (p/ LED)
           filtrado    : out STD_LOGIC;    -- apos debounce
           qualificado : out STD_LOGIC;    -- vai para a MEF
           travado     : out STD_LOGIC );  -- falha: preso em '1'
end condiciona_sensor;

architecture Behavioral of condiciona_sensor is
    signal s1, s2    : std_logic := '0';
    attribute ASYNC_REG : string;
    attribute ASYNC_REG of s1 : signal is "TRUE";
    attribute ASYNC_REG of s2 : signal is "TRUE";

    signal s_in      : std_logic;
    signal filt      : std_logic := '0';
    signal cont_filt : integer range 0 to G_FILTRO_CICLOS := 0;
    signal cont_hold : integer range 0 to G_HOLD_MS := 0;
    signal cont_trav : integer range 0 to G_TRAVADO_MS := 0;
begin

-- 1) sincronizador
process(clk)
begin
    if rising_edge(clk) then
        s1 <= entrada;
        s2 <= s1;
    end if;
end process;

-- 2) inversao opcional
s_in <= not s2 when G_INVERTE else s2;
sinc <= s_in;

-- 3) debounce: muda 'filt' somente apos G_FILTRO_CICLOS amostras iguais
process(clk)
begin
    if rising_edge(clk) then
        if rst = '1' then
            filt      <= '0';
            cont_filt <= 0;
        elsif s_in = filt then
            cont_filt <= 0;
        elsif cont_filt >= G_FILTRO_CICLOS then
            filt      <= s_in;
            cont_filt <= 0;
        else
            cont_filt <= cont_filt + 1;
        end if;
    end if;
end process;
filtrado <= filt;

-- 4) estiramento (persistencia) e 5) detector de travamento
process(clk)
begin
    if rising_edge(clk) then
        if rst = '1' then
            cont_hold <= 0;
            cont_trav <= 0;
        else
            -- estiramento: recarrega enquanto houver '1'
            if filt = '1' then
                cont_hold <= G_HOLD_MS;
            elsif tick_ms = '1' and cont_hold /= 0 then
                cont_hold <= cont_hold - 1;
            end if;
            -- travamento: conta ms continuos em '1'
            if filt = '0' then
                cont_trav <= 0;
            elsif tick_ms = '1' and cont_trav < G_TRAVADO_MS then
                cont_trav <= cont_trav + 1;
            end if;
        end if;
    end if;
end process;

qualificado <= '1' when (filt = '1' or cont_hold /= 0) else '0';
travado     <= '1' when (G_TRAVADO_MS /= 0 and cont_trav >= G_TRAVADO_MS) else '0';

end Behavioral;