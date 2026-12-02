----------------------------------------------------------------------------------
-- Projeto Final de Sistemas Embarcados - Grupo G4
-- Modulo:      supervisor_esp   (autor: Fernao, com Claude)
-- Vigia a ESP32 pelo HEARTBEAT (a ESP inverte o pino a cada 250 ms).
--   * G_FALHA_MS sem nenhuma borda -> ESP travada: modo_degradado = 1,
--     reinicia a ESP (esp_reset = 1 por G_PULSO_MS; o topo puxa o EN para 0)
--     e conta o reset (resets, satura em 15).
--   * Depois do reset espera G_BOOT_MS (boot da ESP) antes de vigiar de novo.
--   * modo_degradado volta a 0 quando a ESP responde de novo e uma
--     varredura completa e entregue (varredura_ok do interface_esp).
-- A central continua funcionando sem a ESP: so a nuvem fica sem dados.
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity supervisor_esp is
    Generic ( G_FALHA_MS : natural := 3_000;
              G_PULSO_MS : natural := 100;
              G_BOOT_MS  : natural := 10_000 );
    Port ( clk, rst, tick_ms : in STD_LOGIC;
           heartbeat      : in  STD_LOGIC;
           varredura_ok   : in  STD_LOGIC;
           esp_reset      : out STD_LOGIC;     -- 1 = segurar a ESP em reset
           modo_degradado : out STD_LOGIC;
           resets         : out STD_LOGIC_VECTOR(3 downto 0) );
end supervisor_esp;

architecture Behavioral of supervisor_esp is
    signal h1, h2, h3 : std_logic := '0';
    attribute ASYNC_REG : string;
    attribute ASYNC_REG of h1, h2 : signal is "TRUE";
    signal borda      : std_logic;

    type t_est is (BOOT, VIGIA, VOLTANDO, RESETANDO);
    signal est    : t_est := BOOT;
    -- o contador precisa alcancar o maior dos tres tempos
    function maior(a, b, c : natural) return natural is
    begin
        if a >= b and a >= c then return a; elsif b >= c then return b; else return c; end if;
    end function;
    constant C_MAX : natural := maior(G_FALHA_MS, G_PULSO_MS, G_BOOT_MS);
    signal cont   : integer range 0 to C_MAX := 0;
    signal modo   : std_logic := '1';
    signal n_rst  : unsigned(3 downto 0) := (others => '0');
begin

process(clk)
begin
    if rising_edge(clk) then
        h1 <= heartbeat; h2 <= h1; h3 <= h2;
    end if;
end process;
borda <= h2 xor h3;

process(clk)
begin
    if rising_edge(clk) then
        if rst = '1' then
            est <= BOOT; cont <= 0; modo <= '1'; n_rst <= (others => '0');
        else
            if tick_ms = '1' and cont < C_MAX then
                cont <= cont + 1;
            end if;
            case est is
                when BOOT =>                     -- ESP ligando: espera sem vigiar
                    if borda = '1' then
                        est <= VOLTANDO; cont <= 0;
                    elsif cont >= G_BOOT_MS then
                        est <= VIGIA; cont <= 0;
                    end if;
                when VOLTANDO =>                 -- ESP viva; falta a 1a varredura completa
                    if borda = '1' then cont <= 0; end if;
                    if varredura_ok = '1' then
                        modo <= '0'; est <= VIGIA; cont <= 0;
                    elsif cont >= G_FALHA_MS then
                        est <= RESETANDO; cont <= 0;
                    end if;
                when VIGIA =>
                    if borda = '1' then
                        cont <= 0;
                        if modo = '1' then est <= VOLTANDO; end if;
                    elsif cont >= G_FALHA_MS then  -- ESP travada
                        est <= RESETANDO; cont <= 0; modo <= '1';
                    end if;
                when RESETANDO =>
                    if cont >= G_PULSO_MS then
                        if n_rst /= 15 then n_rst <= n_rst + 1; end if;
                        est <= BOOT; cont <= 0;
                    end if;
            end case;
        end if;
    end if;
end process;

esp_reset      <= '1' when est = RESETANDO else '0';
modo_degradado <= modo;
resets         <= std_logic_vector(n_rst);

end Behavioral;
