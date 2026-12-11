----------------------------------------------------------------------------------
-- Projeto Final de Sistemas Embarcados - Grupo G4
-- Modulo:      mef_zona
-- Descricao:   MEF generica de uma zona com 2 sensores. As 4 zonas usam este
--              mesmo bloco; so mudam os sensores ligados em sa e sb:
--                zona 1: sa = PIR (HC-SR501),    sb = vibracao (SW-420)
--                zona 2: sa = microfone (KY-038), sb = reed
--                zona 3: sa = toque (TTP223),    sb = laser + LDR
--                zona 4: sa = forca (FSR),       sb = ultrassonico (HC-SR04)
-- Estados:
--   "000" ISOLADA    AL=0 DEG=1   zona isolada (EN = 0)
--   "001" MONITORA   AL=0 DEG=F   central desarmada; faz o diagnostico
--   "010" VIGIA      AL=0 DEG=F   zona armada, aguardando evidencia
--   "011" CONFIRMA   AL=1 DEG=0   1 sensor disparou; conta t ate Tcorr
--   "100" AL_NORMAL  AL=1 DEG=0   AB = 11 dentro do prazo
--   "101" AL_DEG     AL=1 DEG=1   sem confirmacao ate Tcorr, ou F = 1
-- Tempos em ms, contados no pulso tick_ms.
--
-- Ideia central: uma invasao "de verdade" ativa os DOIS sensores (principios
-- fisicos diferentes) dentro do tempo de confirmacao Tcorr. Se so um disparar,
-- a zona ainda alarma, mas como DEGRADADO (AL_DEG), e fica marcada (deg_ret)
-- ate alguem reconhecer (BTNL ou RECONHECER pelo site).
--
-- Saidas para a central: AL (zona em alarme) e DEG (degradado ou falha).
-- O numero do estado (eao) vai para o display.
--
-- Fluxo principal:
--   ISOLADA -> MONITORA -> VIGIA -> CONFIRMA -> AL_NORMAL
--                                       \--------> AL_DEG
--   desarmar (seg = 0) leva VIGIA, CONFIRMA, AL_NORMAL e AL_DEG de volta a MONITORA
--   desligar a chave da zona (en = 0) leva qualquer estado a ISOLADA
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity mef_zona is
    Generic ( G_DIAG_MS : natural := 30_000 );               -- tempo minimo de diagnostico (ms)
    Port ( clk      : in  STD_LOGIC;
           rst      : in  STD_LOGIC;
           tick_ms  : in  STD_LOGIC;                         -- pulso de 1 ms
           en       : in  STD_LOGIC;                         -- chave da zona (SW0..SW3): 0 = isolada
           seg      : in  STD_LOGIC;                         -- central armada (vem da mef_central)
           sa       : in  STD_LOGIC;                         -- sensor A, ja condicionado (1 = ativo)
           sb       : in  STD_LOGIC;                         -- sensor B, ja condicionado (1 = ativo)
           f        : in  STD_LOGIC;                         -- falha: sensor travado, sem eco ou injetada (SW9)
           ack      : in  STD_LOGIC;                         -- reconhecer (BTNL ou RECONHECER remoto)
           tcorr_ms : in  STD_LOGIC_VECTOR(13 downto 0);     -- tempo de confirmacao: 100 ou 3000 ms (SW10)
           al       : out STD_LOGIC;                         -- zona em alarme (estados 3, 4 e 5)
           deg      : out STD_LOGIC;                         -- degradado ou falha (ponto do display)
           armada   : out STD_LOGIC;                         -- zona vigiando ou em alarme
           diag_ok  : out STD_LOGIC;                         -- diagnostico concluido
           eao      : out STD_LOGIC_VECTOR(2 downto 0) );    -- estado atual (para o display)
end mef_zona;

architecture Behavioral of mef_zona is
    -- Codificacao dos estados (o mesmo numero que aparece no display)
    constant ISOLADA   : std_logic_vector(2 downto 0) := "000";
    constant MONITORA  : std_logic_vector(2 downto 0) := "001";
    constant VIGIA     : std_logic_vector(2 downto 0) := "010";
    constant CONFIRMA  : std_logic_vector(2 downto 0) := "011";
    constant AL_NORMAL : std_logic_vector(2 downto 0) := "100";
    constant AL_DEG    : std_logic_vector(2 downto 0) := "101";

    signal ea       : std_logic_vector(2 downto 0) := ISOLADA;   -- estado atual
    signal t        : unsigned(13 downto 0) := (others => '0');  -- ms desde que entrou em CONFIRMA
    signal cont_dg  : integer range 0 to G_DIAG_MS := 0;         -- ms de diagnostico ja cumpridos
    signal diag_i   : std_logic;                                 -- 1 = diagnostico concluido
    signal deg_ret  : std_logic := '0';                          -- marca de degradado retida (ate reconhecer)
    signal evid     : std_logic;                                 -- evidencia: pelo menos um sensor ativo
begin

diag_i <= '1' when cont_dg >= G_DIAG_MS else '0';
evid   <= sa or sb;

-- Maquina de estados (sincrona, uma transicao por ciclo de clock)
process(clk)
begin
    if rising_edge(clk) then
        if rst = '1' then                          -- BTNU: volta ao comeco
            ea      <= ISOLADA;
            t       <= (others => '0');
            cont_dg <= 0;
            deg_ret <= '0';
        elsif en = '0' then                        -- chave da zona desligada: isola e zera o diagnostico
            ea      <= ISOLADA;
            cont_dg <= 0;
        else
            case ea is
                -- 0. Zona isolada. Ao ligar a chave, so entra em servico com a
                --    central desarmada (uma zona nao entra "no meio" de um arme).
                when ISOLADA =>
                    cont_dg <= 0;
                    if seg = '0' then
                        ea <= MONITORA;
                    end if;

                -- 1. Monitora: conta o diagnostico (30 s na zona 1 para o PIR
                --    aquecer; 2 a 3 s nas outras). So passa a VIGIA com a central
                --    armada, o diagnostico concluido e os DOIS sensores em repouso:
                --    um sensor travado em 1 prende a zona aqui.
                when MONITORA =>
                    if tick_ms = '1' and cont_dg < G_DIAG_MS then
                        cont_dg <= cont_dg + 1;
                    end if;
                    if seg = '1' and diag_i = '1' and sa = '0' and sb = '0' then
                        ea <= VIGIA;
                    end if;
                    -- Reconhecer: apaga a marca de degradado, mas so se a zona
                    -- estiver realmente boa (sensores em repouso e sem falha).
                    if ack = '1' and diag_i = '1' and sa = '0' and sb = '0' and f = '0' then
                        deg_ret <= '0';
                    end if;

                -- 2. Vigia: armada e pronta, esperando um sensor.
                when VIGIA =>
                    if seg = '0' then                      -- desarmou
                        ea <= MONITORA;
                    elsif f = '1' and evid = '1' then      -- sensor disparou com a zona em falha
                        ea <= AL_DEG;
                    elsif sa = '1' and sb = '1' then       -- os dois ao mesmo tempo
                        ea <= AL_NORMAL;
                    elsif evid = '1' then                  -- um sensor: vai esperar o outro
                        ea <= CONFIRMA;
                        t  <= (others => '0');             -- zera o cronometro do Tcorr
                    end if;

                -- 3. Confirma: um sensor disparou; espera o segundo por Tcorr ms.
                --    A zona ja conta como alarme (AL = 1) neste estado.
                when CONFIRMA =>
                    if seg = '0' then
                        ea <= MONITORA;
                    elsif f = '1' then                     -- apareceu falha: degradado
                        ea <= AL_DEG;
                    elsif sa = '1' and sb = '1' then       -- o segundo veio a tempo
                        ea <= AL_NORMAL;
                    elsif t >= unsigned(tcorr_ms) then     -- acabou o tempo: so um sensor
                        ea <= AL_DEG;
                    elsif tick_ms = '1' then               -- conta 1 ms
                        t <= t + 1;
                    end if;

                -- 4. Alarme normal: os dois sensores confirmaram.
                when AL_NORMAL =>
                    if seg = '0' then
                        ea <= MONITORA;
                    elsif f = '1' then
                        ea <= AL_DEG;
                    end if;

                -- 5. Alarme degradado: so um sensor, ou zona com falha.
                --    Liga a marca deg_ret, que continua depois do desarme.
                when AL_DEG =>
                    deg_ret <= '1';
                    if seg = '0' then
                        ea <= MONITORA;
                    end if;

                -- Codigos 110 e 111 nao sao usados: protecao contra estado invalido
                when others =>
                    ea <= ISOLADA;
            end case;
        end if;
    end if;
end process;

-- Saidas (dependem so do estado: maquina de Moore, com a falha f em MONITORA/VIGIA)

-- AL: a zona conta como alarme ja em CONFIRMA, para a central comecar o atraso
with ea select
    al <= '1' when CONFIRMA | AL_NORMAL | AL_DEG,
          '0' when others;

-- DEG: sempre em ISOLADA e AL_DEG; em MONITORA/VIGIA mostra a falha atual ou a
-- marca retida; em CONFIRMA/AL_NORMAL mostra so a marca retida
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
