----------------------------------------------------------------------------------
-- Projeto Final de Sistemas Embarcados - Grupo G4
-- Modulo:      mef_zona
-- Descricao:   MEF generica de uma zona com 2 sensores. Zona 1 do G4:
--              sensor A = PIR (HC-SR501), sensor B = vibracao (SW-420).
-- Estados:
--   "000" ISOLADA    AL=0 DEG=1   zona isolada (EN = 0)
--   "001" MONITORA   AL=0 DEG=F   central desarmada; faz o diagnostico
--   "010" VIGIA      AL=0 DEG=F   zona armada, aguardando evidencia
--   "011" CONFIRMA   AL=1 DEG=0   1 sensor disparou; conta t ate Tcorr
--   "100" AL_NORMAL  AL=1 DEG=0   AB = 11 dentro do prazo
--   "101" AL_DEG     AL=1 DEG=1   sem confirmacao ate Tcorr, ou F = 1
-- Tempos em ms, contados no pulso tick_ms.
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity mef_zona is
    Generic ( G_DIAG_MS : natural := 30_000 );
    Port ( clk      : in  STD_LOGIC;
           rst      : in  STD_LOGIC;
           tick_ms  : in  STD_LOGIC;
           en       : in  STD_LOGIC;
           seg      : in  STD_LOGIC;
           sa       : in  STD_LOGIC;
           sb       : in  STD_LOGIC;
           f        : in  STD_LOGIC;
           ack      : in  STD_LOGIC;
           tcorr_ms : in  STD_LOGIC_VECTOR(13 downto 0);
           al       : out STD_LOGIC;
           deg      : out STD_LOGIC;
           armada   : out STD_LOGIC;
           diag_ok  : out STD_LOGIC;
           eao      : out STD_LOGIC_VECTOR(2 downto 0) );
end mef_zona;

architecture Behavioral of mef_zona is
    constant ISOLADA   : std_logic_vector(2 downto 0) := "000";
    constant MONITORA  : std_logic_vector(2 downto 0) := "001";
    constant VIGIA     : std_logic_vector(2 downto 0) := "010";
    constant CONFIRMA  : std_logic_vector(2 downto 0) := "011";
    constant AL_NORMAL : std_logic_vector(2 downto 0) := "100";
    constant AL_DEG    : std_logic_vector(2 downto 0) := "101";

    signal ea       : std_logic_vector(2 downto 0) := ISOLADA;
    signal t        : unsigned(13 downto 0) := (others => '0');
    signal cont_dg  : integer range 0 to G_DIAG_MS := 0;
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
            ea      <= ISOLADA;
            cont_dg <= 0;
        else
            case ea is
                when ISOLADA =>
                    cont_dg <= 0;
                    if seg = '0' then
                        ea <= MONITORA;
                    end if;

                when MONITORA =>
                    if tick_ms = '1' and cont_dg < G_DIAG_MS then
                        cont_dg <= cont_dg + 1;
                    end if;
                    if seg = '1' and diag_i = '1' and sa = '0' and sb = '0' then
                        ea <= VIGIA;
                    end if;
                    if ack = '1' and diag_i = '1' and sa = '0' and sb = '0' and f = '0' then
                        deg_ret <= '0';
                    end if;

                when VIGIA =>
                    if seg = '0' then
                        ea <= MONITORA;
                    elsif f = '1' and evid = '1' then
                        ea <= AL_DEG;
                    elsif sa = '1' and sb = '1' then
                        ea <= AL_NORMAL;
                    elsif evid = '1' then
                        ea <= CONFIRMA;
                        t  <= (others => '0');
                    end if;

                when CONFIRMA =>
                    if seg = '0' then
                        ea <= MONITORA;
                    elsif f = '1' then
                        ea <= AL_DEG;
                    elsif sa = '1' and sb = '1' then
                        ea <= AL_NORMAL;
                    elsif t >= unsigned(tcorr_ms) then
                        ea <= AL_DEG;
                    elsif tick_ms = '1' then
                        t <= t + 1;
                    end if;

                when AL_NORMAL =>
                    if seg = '0' then
                        ea <= MONITORA;
                    elsif f = '1' then
                        ea <= AL_DEG;
                    end if;

                when AL_DEG =>
                    deg_ret <= '1';
                    if seg = '0' then
                        ea <= MONITORA;
                    end if;

                when others =>
                    ea <= ISOLADA;
            end case;
        end if;
    end if;
end process;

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