----------------------------------------------------------------------------------
-- condiciona_sensor: sincronizador 2FF, inversao opcional, debounce,
-- estiramento (persistencia) e detector de sensor travado em '1'.
-- G_TRAVADO_MS = 0 desliga o detector.
--
-- Todo sensor passa por este bloco antes de chegar a maquina de estados da zona.
-- Ele resolve quatro problemas, nesta ordem:
--
--   entrada -> [1 sincroniza] -> [2 inverte?] -> [3 filtra] -> [4 estica] -> qualificado
--                                                     |
--                                                     +-> [contador de travado] -> travado
--
--   1. Sincronizador de 2 flip-flops: o sensor muda a qualquer momento, fora do
--      clock. Ler um sinal assincrono direto pode gerar metaestabilidade (o
--      flip-flop fica "entre 0 e 1" por um instante). Dois flip-flops em serie
--      dao tempo para o valor se firmar.
--   2. Inversao (G_INVERTE): alguns modulos sao ativos em '0'. Aqui todos viram
--      "1 = sensor ativo". Ex.: o modulo de forca da zona 4 e invertido.
--   3. Filtro (debounce): o valor novo so e aceito depois de ficar estavel por
--      G_FILTRO_CICLOS ciclos. Elimina ruido e repique de contato (reed, botoes).
--   4. Estiramento (hold): mantem a saida em '1' por G_HOLD_MS depois que o
--      sensor volta a '0'. Pulsos curtos (uma batida no SW-420, uma palma no
--      microfone) ficam longos o suficiente para a maquina de estados ver.
--   +  Detector de travado: se o sensor ficar em '1' por G_TRAVADO_MS seguidos,
--      a saida "travado" sobe e a zona entra em falha (DEG).
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity condiciona_sensor is
    Generic ( G_FILTRO_CICLOS : natural := 2_000_000;  -- 20 ms a 100 MHz
              G_HOLD_MS       : natural := 0;          -- 0 = sem estiramento
              G_TRAVADO_MS    : natural := 0;          -- 0 = sem detector
              G_INVERTE       : boolean := false );    -- true = modulo ativo em '0'
    Port ( clk         : in  STD_LOGIC;
           rst         : in  STD_LOGIC;
           tick_ms     : in  STD_LOGIC;                -- pulso de 1 ms (tick_1ms)
           entrada     : in  STD_LOGIC;                -- pino do sensor (assincrono)
           sinc        : out STD_LOGIC;                -- depois do sincronizador e da inversao
           filtrado    : out STD_LOGIC;                -- depois do filtro
           qualificado : out STD_LOGIC;                -- depois do estiramento: e o que a zona usa
           travado     : out STD_LOGIC );              -- '1' = sensor travado em '1' (falha)
end condiciona_sensor;

architecture Behavioral of condiciona_sensor is
    -- Flip-flops do sincronizador. O atributo ASYNC_REG avisa o Vivado que eles
    -- recebem um sinal assincrono: ele os coloca lado a lado no chip e nao
    -- tenta otimiza-los.
    signal s1, s2    : std_logic := '0';
    attribute ASYNC_REG : string;
    attribute ASYNC_REG of s1 : signal is "TRUE";
    attribute ASYNC_REG of s2 : signal is "TRUE";

    signal s_in      : std_logic;                                   -- sinal sincronizado (e invertido, se for o caso)
    signal filt      : std_logic := '0';                            -- valor aceito pelo filtro
    signal cont_filt : integer range 0 to G_FILTRO_CICLOS := 0;     -- ha quantos ciclos s_in difere de filt
    signal cont_hold : integer range 0 to G_HOLD_MS := 0;           -- ms que faltam de estiramento
    signal cont_trav : integer range 0 to G_TRAVADO_MS := 0;        -- ha quantos ms o sensor esta em '1'
begin

-- 1. Sincronizador de 2 flip-flops: entrada -> s1 -> s2
process(clk)
begin
    if rising_edge(clk) then
        s1 <= entrada;
        s2 <= s1;
    end if;
end process;

-- 2. Inversao opcional (decidida na sintese: nao gasta logica a mais)
s_in <= not s2 when G_INVERTE else s2;
sinc <= s_in;

-- 3. Filtro (debounce): conta ha quantos ciclos a entrada esta diferente do
--    valor aceito. Se ela voltar antes do fim, a contagem zera (era ruido).
--    So depois de G_FILTRO_CICLOS ciclos seguidos o valor novo e aceito.
process(clk)
begin
    if rising_edge(clk) then
        if rst = '1' then
            filt      <= '0';
            cont_filt <= 0;
        elsif s_in = filt then                    -- igual ao aceito: nada mudou
            cont_filt <= 0;
        elsif cont_filt >= G_FILTRO_CICLOS then   -- diferente ha tempo suficiente: aceita
            filt      <= s_in;
            cont_filt <= 0;
        else                                      -- diferente, mas ainda pouco tempo
            cont_filt <= cont_filt + 1;
        end if;
    end if;
end process;
filtrado <= filt;

-- 4. Estiramento e detector de travado (os dois contam em ms, com tick_ms)
process(clk)
begin
    if rising_edge(clk) then
        if rst = '1' then
            cont_hold <= 0;
            cont_trav <= 0;
        else
            -- Estiramento: enquanto o sensor esta ativo, recarrega o contador;
            -- quando ele volta a '0', o contador desce 1 a cada ms ate zerar.
            if filt = '1' then
                cont_hold <= G_HOLD_MS;
            elsif tick_ms = '1' and cont_hold /= 0 then
                cont_hold <= cont_hold - 1;
            end if;
            -- Travado: conta os ms com o sensor em '1'; qualquer '0' zera.
            if filt = '0' then
                cont_trav <= 0;
            elsif tick_ms = '1' and cont_trav < G_TRAVADO_MS then
                cont_trav <= cont_trav + 1;
            end if;
        end if;
    end if;
end process;

-- Saida usada pela zona: sensor ativo agora OU ainda dentro do estiramento
qualificado <= '1' when (filt = '1' or cont_hold /= 0) else '0';
-- Falha: ativo por G_TRAVADO_MS seguidos (G_TRAVADO_MS = 0 desliga)
travado     <= '1' when (G_TRAVADO_MS /= 0 and cont_trav >= G_TRAVADO_MS) else '0';

end Behavioral;
