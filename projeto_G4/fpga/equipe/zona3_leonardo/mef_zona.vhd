----------------------------------------------------------------------------------
-- Projeto Final de Sistemas Embarcados - Grupo G4
-- Modulo:      mef_zona
-- Descricao:   MEF generica de uma zona com 2 sensores (slides 11 a 15 do
--              enunciado). No enunciado o exemplo usa R e U; aqui R -> A e
--              U -> B. O MESMO arquivo serve para todas as zonas do G4:
--                Zona 1: A = PIR (HC-SR501, "P")   B = vibracao (SW-420, "V")
--                Zona 3: A = toque (TTP223, "C")   B = barreira optica ("O")
--
-- Estados (ea = estado atual, codificado como no projeto do professor):
--   "000" ISOLADA    AL=0 DEG=1   zona isolada (EN = 0)
--   "001" MONITORA   AL=0 DEG=F   central desarmada; faz o diagnostico
--   "010" VIGIA      AL=0 DEG=F   zona armada, aguardando evidencia
--   "011" CONFIRMA   AL=1 DEG=0   1 sensor disparou; conta t ate Tcorr
--   "100" AL_NORMAL  AL=1 DEG=0   AB = 11 dentro do prazo (confirmado)
--   "101" AL_DEG     AL=1 DEG=1   sem confirmacao ate Tcorr, ou F = 1
--
-- Regras:
--   * EN = 0 leva a ISOLADA de qualquer estado (prioridade maxima).
--   * ISOLADA -> MONITORA quando EN = 1 e a central esta desarmada.
--     Ao entrar em MONITORA reinicia o diagnostico (G_DIAG_MS), que cobre o
--     tempo de estabilizacao dos sensores (PIR ~30 a 60 s; TTP223 ~0,5 s).
--   * MONITORA -> VIGIA: arme aceito, diagnostico concluido e A = B = 0.
--   * VIGIA: AB = 01/10 -> CONFIRMA (t = 0); AB = 11 -> AL_NORMAL;
--            F = 1 e alguma evidencia -> AL_DEG (sem espera).
--   * CONFIRMA: AB = 11 com t <= Tcorr -> AL_NORMAL (11 tem prioridade no
--            limite); t >= Tcorr sem 11 -> AL_DEG. 01 -> 10 -> 00 NAO
--            reinicia t. F = 1 -> AL_DEG.
--   * AL_NORMAL: F = 1 -> AL_DEG.
--   * Desarme (armar = 0) em qualquer estado armado -> MONITORA. AL fica
--     retido ate o desarme.
--   * DEG tardio fica retido (deg_ret) ate reconhecimento (ack) com teste
--     valido: central desarmada, diagnostico OK, A = B = 0 e F = 0.
--     Decisao do grupo: o DEG retido aparece na saida em todos os estados.
--
-- Tempos em ms, contados no pulso tick_ms (1 ms com tick_1ms padrao).
-- Portas so std_logic / std_logic_vector para permitir "Add Module" no
-- Block Design, igual aos modulos do professor.
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity mef_zona is
    Generic ( G_DIAG_MS : natural := 30_000 );            -- diagnostico / aquecimento
    Port ( clk      : in  STD_LOGIC;
           rst      : in  STD_LOGIC;
           tick_ms  : in  STD_LOGIC;
           en       : in  STD_LOGIC;                      -- 1 = zona habilitada
           seg      : in  STD_LOGIC;                      -- 1 = central armada (como 'seg' do professor)
           sa       : in  STD_LOGIC;                      -- sensor A qualificado
           sb       : in  STD_LOGIC;                      -- sensor B qualificado
           f        : in  STD_LOGIC;                      -- falha diagnosticada
           ack      : in  STD_LOGIC;                      -- pulso de reconhecimento do DEG
           tcorr_ms : in  STD_LOGIC_VECTOR(13 downto 0);  -- Tcorr em ms (0 a 16383)
           al       : out STD_LOGIC;                      -- AL_Z (alarme da zona)
           deg      : out STD_LOGIC;                      -- DEG_Z (degradacao)
           armada   : out STD_LOGIC;                      -- zona em VIGIA/CONFIRMA/AL_*
           diag_ok  : out STD_LOGIC;                      -- diagnostico concluido
           eao      : out STD_LOGIC_VECTOR(2 downto 0) ); -- estado atual (debug/display)
end mef_zona;

architecture Behavioral of mef_zona is
    constant ISOLADA   : std_logic_vector(2 downto 0) := "000";
    constant MONITORA  : std_logic_vector(2 downto 0) := "001";
    constant VIGIA     : std_logic_vector(2 downto 0) := "010";
    constant CONFIRMA  : std_logic_vector(2 downto 0) := "011";
    constant AL_NORMAL : std_logic_vector(2 downto 0) := "100";
    constant AL_DEG    : std_logic_vector(2 downto 0) := "101";

    signal ea       : std_logic_vector(2 downto 0) := ISOLADA;
    signal t        : unsigned(13 downto 0) := (others => '0');   -- tempo em CONFIRMA (ms)
    signal cont_dg  : integer range 0 to G_DIAG_MS := 0;           -- tempo de diagnostico
    signal diag_i   : std_logic;
    signal deg_ret  : std_logic := '0';
    signal evid     : std_logic;
begin

diag_i <= '1' when cont_dg >= G_DIAG_MS else '0';
evid   <= sa or sb;

process(clk)
begin
    if rising_edge(clk) then
        if rst = '1' then
            ea      <= ISOLADA;
            t       <= (others => '0');
            cont_dg <= 0;
            deg_ret <= '0';
        elsif en = '0' then
            -- isolamento de teste tem prioridade sobre tudo
            ea      <= ISOLADA;
            cont_dg <= 0;
        else
            case ea is
                when ISOLADA =>
                    cont_dg <= 0;
                    if seg = '0' then
                        ea <= MONITORA;               -- inicia o diagnostico
                    end if;

                when MONITORA =>
                    if tick_ms = '1' and cont_dg < G_DIAG_MS then
                        cont_dg <= cont_dg + 1;
                    end if;
                    if seg = '1' and diag_i = '1' and sa = '0' and sb = '0' then
                        ea <= VIGIA;                  -- arme aceito
                    end if;
                    -- reconhecimento do DEG retido com teste valido
                    if ack = '1' and diag_i = '1' and sa = '0' and sb = '0' and f = '0' then
                        deg_ret <= '0';
                    end if;

                when VIGIA =>
                    if seg = '0' then
                        ea <= MONITORA;
                    elsif f = '1' and evid = '1' then
                        ea <= AL_DEG;                 -- falha: sem espera
                    elsif sa = '1' and sb = '1' then
                        ea <= AL_NORMAL;
                    elsif evid = '1' then
                        ea <= CONFIRMA;
                        t  <= (others => '0');        -- inicia t = 0
                    end if;

                when CONFIRMA =>
                    if seg = '0' then
                        ea <= MONITORA;
                    elsif f = '1' then
                        ea <= AL_DEG;                 -- F = 1 com AL retido
                    elsif sa = '1' and sb = '1' then
                        ea <= AL_NORMAL;              -- 11 tem prioridade no limite
                    elsif t >= unsigned(tcorr_ms) then
                        ea <= AL_DEG;
                    elsif tick_ms = '1' then
                        t <= t + 1;                   -- 01, 10 ou 00 nao reiniciam t
                    end if;

                when AL_NORMAL =>
                    if seg = '0' then
                        ea <= MONITORA;
                    elsif f = '1' then
                        ea <= AL_DEG;
                    end if;

                when AL_DEG =>
                    deg_ret <= '1';                   -- DEG fica retido
                    if seg = '0' then
                        ea <= MONITORA;
                    end if;

                when others =>                        -- codigos 110 e 111: estado seguro
                    ea <= ISOLADA;
            end case;
        end if;
    end if;
end process;

-- saidas (Moore)
with ea select
    al <= '1' when CONFIRMA | AL_NORMAL | AL_DEG,
          '0' when others;

with ea select
    deg <= '1'                          when ISOLADA | AL_DEG,
           f or deg_ret                 when MONITORA | VIGIA,
           deg_ret                      when CONFIRMA | AL_NORMAL,
           '1'                          when others;

with ea select
    armada <= '1' when VIGIA | CONFIRMA | AL_NORMAL | AL_DEG,
              '0' when others;

diag_ok <= diag_i;
eao     <= ea;

end Behavioral;