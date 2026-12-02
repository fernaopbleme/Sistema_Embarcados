----------------------------------------------------------------------------------
-- Projeto Final de Sistemas Embarcados - Grupo G4
-- Modulo:      zona3
-- Autor:       Leonardo (original em fpga/equipe/zona3_leonardo)
-- G4 (integracao, Fernao): mudancas marcadas com "-- G4:"
--   1) entrada pres: laco de presenca do RJ45 (aberto = cabo solto) entra na falha F
--   2) saida pronta: zona em repouso, usada pela unidade_controle para aceitar o arme
-- Descricao:   Zona 3 completa (par C + O da reserva do G4):
--                sensor A = toque capacitivo TTP223 ("C")
--                sensor B = barreira optica, emissor laser/IR + receptor ("O")
--              Condicionamento dos dois sensores, modo TESTE (injecao de
--              estimulos), composicao da falha F, selecao de Tcorr e a MEF
--              da zona (mef_zona, a mesma da Zona 1).
--              Este e o bloco que entra no Block Design da central
--              (Add Module), ligando al_z3 na entrada z3 da
--              'unidade_controle' do professor.
--
-- Polaridade (evidencia = '1' depois do condicionamento):
--   TTP223 (padrao de fabrica): OUT = 1 enquanto houver toque -> sem inversao.
--   Receptor optico comum (modulo receptor laser): OUT = 1 com feixe
--   recebido e OUT = 0 com feixe interrompido -> G_INVERTE_OPT = true.
--   Com a inversao e o PULLDOWN do XDC, um fio do receptor solto le '0',
--   vira "feixe interrompido" permanente e, apos G_TRAV_OPT_MS, gera F
--   (desconexao supervisionada pedida no slide 15).
--
-- Tcorr (tcorr_sel): "00" = 100 ms (valor do enunciado), "01" = 1 s,
--                    "10" = 3 s, "11" = 5 s.
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity zona3 is
    Generic ( G_FILTRO_PRES   : natural := 2_000_000;  -- G4: 20 ms no laco de presenca
              G_DIAG_MS        : natural := 3_000;      -- calibracao do TTP223 + alinhamento
              G_FILTRO_TOQ     : natural := 2_000_000;  -- 20 ms
              G_FILTRO_OPT     : natural := 100_000;    -- 1 ms
              G_HOLD_TOQ_MS    : natural := 1_000;      -- estica o toque por 1 s
              G_HOLD_OPT_MS    : natural := 1_000;      -- estica a interrupcao do feixe por 1 s
              G_TRAV_TOQ_MS    : natural := 30_000;     -- toque em '1' por 30 s = travado
              G_TRAV_OPT_MS    : natural := 10_000;     -- feixe interrompido por 10 s = falha
              G_INVERTE_TOQ    : boolean := false;      -- true se o TTP223 estiver em modo ativo em 0
              G_INVERTE_OPT    : boolean := true );     -- false se o receptor der 1 com feixe cortado
    Port ( clk        : in  STD_LOGIC;
           rst        : in  STD_LOGIC;
           tick_ms    : in  STD_LOGIC;
           toq        : in  STD_LOGIC;                     -- JC7: OUT (I/O) do TTP223
           opt        : in  STD_LOGIC;                     -- JC8: OUT do receptor optico
           pres       : in  STD_LOGIC;                     -- G4: laco de presenca (0 = cabo ligado)
           seg        : in  STD_LOGIC;                     -- arme da central
           en_z3      : in  STD_LOGIC;                     -- 1 = zona habilitada
           teste      : in  STD_LOGIC;                     -- 1 = modo TESTE
           forca_toq  : in  STD_LOGIC;                     -- estimulo A no modo TESTE
           forca_opt  : in  STD_LOGIC;                     -- estimulo B no modo TESTE
           falha_inj  : in  STD_LOGIC;                     -- falha injetada (F)
           ack        : in  STD_LOGIC;                     -- pulso de reconhecimento
           tcorr_sel  : in  STD_LOGIC_VECTOR(1 downto 0);
           al_z3      : out STD_LOGIC;
           deg_z3     : out STD_LOGIC;
           armada_z3  : out STD_LOGIC;
           diag_ok    : out STD_LOGIC;
           f_z3       : out STD_LOGIC;
           toq_sinc   : out STD_LOGIC;
           opt_sinc   : out STD_LOGIC;
           toq_q      : out STD_LOGIC;
           opt_q      : out STD_LOGIC;
           pronta     : out STD_LOGIC;                     -- G4: pode armar
           pres_ok    : out STD_LOGIC;                     -- G4: cabo da zona ligado
           ea_z3      : out STD_LOGIC_VECTOR(2 downto 0) );
end zona3;

architecture Behavioral of zona3 is

component condiciona_sensor is
    Generic ( G_FILTRO_CICLOS : natural;
              G_HOLD_MS       : natural;
              G_TRAVADO_MS    : natural;
              G_INVERTE       : boolean );
    Port ( clk, rst, tick_ms, entrada : in STD_LOGIC;
           sinc, filtrado, qualificado, travado : out STD_LOGIC );
end component;

component mef_zona is
    Generic ( G_DIAG_MS : natural );
    Port ( clk, rst, tick_ms, en, seg, sa, sb, f, ack : in STD_LOGIC;
           tcorr_ms : in  STD_LOGIC_VECTOR(13 downto 0);
           al, deg, armada, diag_ok : out STD_LOGIC;
           eao      : out STD_LOGIC_VECTOR(2 downto 0) );
end component;

    signal toq_qi, opt_qi     : std_logic;
    signal toq_trav, opt_trav : std_logic;
    signal sa, sb, f          : std_logic;
    signal pres_ab            : std_logic;   -- G4: laco aberto (filtrado)
    signal al_i, deg_i, diag_i : std_logic;  -- G4: copias internas para calcular pronta
    signal ea_i               : std_logic_vector(2 downto 0);
    signal tcorr              : std_logic_vector(13 downto 0);
begin

cond_toq: condiciona_sensor
    generic map ( G_FILTRO_CICLOS => G_FILTRO_TOQ,
                  G_HOLD_MS       => G_HOLD_TOQ_MS,
                  G_TRAVADO_MS    => G_TRAV_TOQ_MS,
                  G_INVERTE       => G_INVERTE_TOQ )
    port map ( clk => clk, rst => rst, tick_ms => tick_ms, entrada => toq,
               sinc => toq_sinc, filtrado => open,
               qualificado => toq_qi, travado => toq_trav );

cond_opt: condiciona_sensor
    generic map ( G_FILTRO_CICLOS => G_FILTRO_OPT,
                  G_HOLD_MS       => G_HOLD_OPT_MS,
                  G_TRAVADO_MS    => G_TRAV_OPT_MS,
                  G_INVERTE       => G_INVERTE_OPT )
    port map ( clk => clk, rst => rst, tick_ms => tick_ms, entrada => opt,
               sinc => opt_sinc, filtrado => open,
               qualificado => opt_qi, travado => opt_trav );

-- G4: laco de presenca. O pino 7 do RJ45 vai ao GND no comodo e tem pull-up
-- na central: cabo ligado le 0; cabo solto ou cortado le 1 -> falha F.
cond_pres: condiciona_sensor
    generic map ( G_FILTRO_CICLOS => G_FILTRO_PRES, G_HOLD_MS => 0,
                  G_TRAVADO_MS => 0, G_INVERTE => false )
    port map ( clk => clk, rst => rst, tick_ms => tick_ms, entrada => pres,
               sinc => open, filtrado => pres_ab, qualificado => open, travado => open );
pres_ok <= not pres_ab;

-- modo TESTE: os estimulos substituem os sensores (injecao de falhas)
sa <= forca_toq when teste = '1' else toq_qi;
sb <= forca_opt when teste = '1' else opt_qi;

-- falha diagnosticada: injetada pela chave, toque travado ou feixe
-- interrompido por muito tempo (desalinhamento ou receptor desconectado)
f <= falha_inj or toq_trav or opt_trav or pres_ab;   -- G4: + laco aberto

with tcorr_sel select
    tcorr <= std_logic_vector(to_unsigned(100,  14)) when "00",
             std_logic_vector(to_unsigned(1000, 14)) when "01",
             std_logic_vector(to_unsigned(3000, 14)) when "10",
             std_logic_vector(to_unsigned(5000, 14)) when others;

mef: mef_zona
    generic map ( G_DIAG_MS => G_DIAG_MS )
    port map ( clk => clk, rst => rst, tick_ms => tick_ms,
               en => en_z3, seg => seg, sa => sa, sb => sb, f => f, ack => ack,
               tcorr_ms => tcorr,
               al => al_i, deg => deg_i, armada => armada_z3,          -- G4: via sinais internos
               diag_ok => diag_i, eao => ea_i );

al_z3   <= al_i;
deg_z3  <= deg_i;
diag_ok <= diag_i;
ea_z3   <= ea_i;

-- G4: pronta = zona isolada (nao impede o arme) ou em MONITORA com diagnostico
-- concluido, sensores em repouso e sem DEG (DEG em MONITORA = F ou DEG retido).
pronta <= '1' when en_z3 = '0' else
          '1' when ea_i = "001" and diag_i = '1' and sa = '0' and sb = '0' and deg_i = '0' else
          '0';

toq_q <= sa;
opt_q <= sb;
f_z3  <= f;

end Behavioral;