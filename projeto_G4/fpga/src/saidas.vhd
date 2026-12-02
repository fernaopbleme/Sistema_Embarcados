----------------------------------------------------------------------------------
-- Projeto Final de Sistemas Embarcados - Grupo G4
-- Modulo:      saidas   (autor: Fernao, com Claude)
-- Liga as contramedidas a partir do estado da central.
--   buzzer : continuo no ALARME; bipes curtos (100 ms por segundo) no atraso
--            de entrada, avisando quem entrou que precisa desarmar.
--   estrobo_en / cerca_en : VERSAO PROVISORIA para a integracao funcionar.
--            Leonardo e Rafael vao escrever estrobo e cerca: troquem o codigo
--            dentro deste bloco mantendo as portas (ou instanciem os modulos
--            deles aqui) e o resto do projeto nao muda.
--            Provisorio: estrobo pisca 2 Hz (G_ESTROBO_PISCA = true, LED com
--            MOSFET) ou fica em nivel (false, para habilitar um 555);
--            cerca liga no ALARME.
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity saidas is
    Generic ( G_ESTROBO_PISCA : boolean := true;
              G_MEIO_PISCA_MS : natural := 250 );   -- 250 ms aceso, 250 ms apagado = 2 Hz
    Port ( clk, rst, tick_ms : in STD_LOGIC;
           alarme     : in  STD_LOGIC;   -- central em ALARME
           atraso     : in  STD_LOGIC;   -- central contando o atraso de entrada
           buzzer     : out STD_LOGIC;
           estrobo_en : out STD_LOGIC;
           cerca_en   : out STD_LOGIC );
end saidas;

architecture Behavioral of saidas is
    signal cont_ms : integer range 0 to 999 := 0;
    signal pisca   : std_logic := '0';
    signal cont_p  : integer range 0 to G_MEIO_PISCA_MS := 0;
begin

process(clk)
begin
    if rising_edge(clk) then
        if rst = '1' then
            cont_ms <= 0; cont_p <= 0; pisca <= '0';
        elsif tick_ms = '1' then
            if cont_ms = 999 then cont_ms <= 0; else cont_ms <= cont_ms + 1; end if;
            if cont_p >= G_MEIO_PISCA_MS - 1 then
                cont_p <= 0; pisca <= not pisca;
            else
                cont_p <= cont_p + 1;
            end if;
        end if;
    end if;
end process;

buzzer <= '1' when alarme = '1' else
          '1' when atraso = '1' and cont_ms < 100 else
          '0';

estrobo_en <= (alarme and pisca) when G_ESTROBO_PISCA else alarme;
cerca_en   <= alarme;

end Behavioral;
