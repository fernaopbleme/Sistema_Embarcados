----------------------------------------------------------------------------------
-- Projeto Final de Sistemas Embarcados - Grupo G4
-- Modulo:      interface_esp   (autor: Fernao, com Claude)
-- Protocolo:   docs/protocolo_fpga_esp.md (mesmos numeros de esp32/alarme_g4/protocolo.h)
--
-- 1) MENSAGENS FPGA -> ESP32: 8 bits em 2 nibbles por DADOS[3:0].
--    1o nibble = endereco (INICIO = 1), 2o nibble = valor (INICIO = 0).
--    Cada nibble: DADOS -> REQ=1 -> espera ACK=1 -> REQ=0 -> espera ACK=0.
--    Envia quando um valor muda e, a cada 1 s, uma varredura completa
--    (enderecos 0 a 10 e depois 15 = fim da varredura).
--    Sem ACK em G_TIMEOUT_MS: solta REQ e reenvia a mensagem inteira.
-- 2) COMANDOS ESP32 -> FPGA: 4 linhas {EXT_REQ, RECONHECE_REQ, DISARM_REQ, ARM_REQ}
--    formam um codigo de 4 bits. A ESP sobe as linhas do codigo juntas; o FPGA
--    espera 2 ms (assentar) depois da primeira subida e le o codigo:
--      0001 ARMAR   0010 DESARMAR   0100 RECONHECER   0111 DISPARAR
--      10zz REATIVAR zona zz+1      11zz ISOLAR zona zz+1    outros: recusado
--    O FPGA responde CMD_OK (1 aceito / 0 recusado) e sobe CMD_ACK;
--    a ESP solta as linhas; o FPGA solta CMD_ACK.
--    ISOLAR/REATIVAR: mascara iso_out (a zona so vigia com a chave ligada E sem isolamento).
--    DISPARAR: so com a central armada (ARMADO, ATRASO ou ALARME); fica em 1 ate o desarme
--    e leva a unidade_controle direto ao ALARME, sem esperar o atraso (usado pela IA).
-- 3) seg (arme): registrador unico. Arma com borda de subida da chave SW0
--    ou ARM_REQ, so se a central esta desarmada e todas as zonas prontas.
--    Desarma com borda de descida da SW0 ou DISARM_REQ (sempre aceito).
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity interface_esp is
    Generic ( G_TIMEOUT_MS   : natural := 2;        -- espera maxima pelo ACK
              G_VARREDURA_MS : natural := 1_000;    -- periodo da varredura completa
              G_ASSENTA_MS   : natural := 2 );      -- espera as 4 linhas do codigo assentarem
    Port ( clk, rst, tick_ms : in STD_LOGIC;
           -- estado do sistema (ja no dominio de 100 MHz)
           central_cod : in  STD_LOGIC_VECTOR(2 downto 0);   -- 0 a 4 (end. 0)
           zonas_val   : in  STD_LOGIC_VECTOR(15 downto 0);  -- 4 nibbles {F, eao}, zona 1 em (3..0)
           sens_val    : in  STD_LOGIC_VECTOR(15 downto 0);  -- 4 nibbles {pronta, pres_ok, s2, s1}
           atraso_idx  : in  STD_LOGIC_VECTOR(2 downto 0);   -- end. 9
           wdt_cont    : in  STD_LOGIC_VECTOR(3 downto 0);   -- end. 10
           -- arme
           sw_armar    : in  STD_LOGIC;     -- SW0 sincronizada
           prontas     : in  STD_LOGIC;     -- todas as zonas prontas
           desarmada   : in  STD_LOGIC;     -- central em DESARMADO
           seg_out     : out STD_LOGIC;     -- vai para a unidade_controle e temporizador
           iso_out     : out STD_LOGIC_VECTOR(4 downto 1);  -- zonas isoladas pelo app
           dispara_out : out STD_LOGIC;     -- DISPARAR aceito: alarme ja, sem atraso
           ack_out     : out STD_LOGIC;     -- pulso de reconhecimento vindo do app
           varredura_ok: out STD_LOGIC;     -- pulso: uma varredura completa foi entregue
           -- pinos da ESP32
           esp_dados   : out STD_LOGIC_VECTOR(3 downto 0);
           esp_req     : out STD_LOGIC;
           esp_inicio  : out STD_LOGIC;
           esp_ack     : in  STD_LOGIC;
           esp_cmd_ack : out STD_LOGIC;
           esp_cmd_ok  : out STD_LOGIC;
           esp_arm_req, esp_disarm_req, esp_rec_req, esp_ext_req : in STD_LOGIC );
end interface_esp;

architecture Behavioral of interface_esp is
    -- sincronizadores das entradas vindas da ESP32
    signal a1, a2, m1, m2, d1, d2, r1, r2, x1, x2 : std_logic := '0';
    attribute ASYNC_REG : string;
    attribute ASYNC_REG of a1, a2, m1, m2, d1, d2, r1, r2, x1, x2 : signal is "TRUE";

    -- tabela de mensagens: enderecos 0 a 10
    type t_tab is array (0 to 10) of std_logic_vector(3 downto 0);
    signal atual, ultimo : t_tab := (others => (others => '0'));
    signal sujo          : std_logic_vector(0 to 10) := (others => '1');
    signal var_pend      : std_logic := '0';
    signal var_seq       : unsigned(3 downto 0) := (others => '0');
    signal cont_var      : integer range 0 to G_VARREDURA_MS := 0;

    -- envio
    type t_tx is (OCIOSO, N1_DADO, N1_REQ, N1_SOLTA, N2_DADO, N2_REQ, N2_SOLTA, FIM, ABORTA);
    signal tx       : t_tx := OCIOSO;
    signal tx_end   : std_logic_vector(3 downto 0) := (others => '0');
    signal tx_val   : std_logic_vector(3 downto 0) := (others => '0');
    signal cont_to  : integer range 0 to G_TIMEOUT_MS + 1 := 0;

    -- comandos
    type t_cmd is (C_OCIOSO, C_ASSENTA, C_ESPERA);
    signal cmd      : t_cmd := C_OCIOSO;
    signal codigo   : std_logic_vector(3 downto 0);
    signal cont_as  : integer range 0 to G_ASSENTA_MS := 0;
    signal seg_reg  : std_logic := '0';
    signal iso_reg  : std_logic_vector(4 downto 1) := (others => '0');
    signal disp_reg : std_logic := '0';
    signal central_armada : std_logic;
    signal sw_ant   : std_logic := '0';
begin

-- tabela com o valor atual de cada endereco
atual(0)  <= '0' & central_cod;
atual(1)  <= zonas_val(3 downto 0);
atual(2)  <= zonas_val(7 downto 4);
atual(3)  <= zonas_val(11 downto 8);
atual(4)  <= zonas_val(15 downto 12);
atual(5)  <= sens_val(3 downto 0);
atual(6)  <= sens_val(7 downto 4);
atual(7)  <= sens_val(11 downto 8);
atual(8)  <= sens_val(15 downto 12);
atual(9)  <= '0' & atraso_idx;
atual(10) <= wdt_cont;

codigo <= x2 & r2 & d2 & m2;   -- {EXT, REC, DISARM, ARM}
central_armada <= '1' when central_cod = "010" or central_cod = "011" or central_cod = "100" else '0';

process(clk)
begin
    if rising_edge(clk) then
        a1 <= esp_ack;        a2 <= a1;
        m1 <= esp_arm_req;    m2 <= m1;
        d1 <= esp_disarm_req; d2 <= d1;
        r1 <= esp_rec_req;    r2 <= r1;
        x1 <= esp_ext_req;    x2 <= x1;
    end if;
end process;

---------------------------------------------------------------- envio
process(clk)
    variable achou : boolean;
begin
    if rising_edge(clk) then
        varredura_ok <= '0';
        if rst = '1' then
            tx <= OCIOSO; esp_req <= '0'; esp_inicio <= '0'; esp_dados <= (others => '0');
            sujo <= (others => '1'); var_pend <= '1'; cont_var <= 0; var_seq <= (others => '0');
            ultimo <= (others => (others => '0'));
        else
            -- (a) mudou -> marca para enviar
            for i in 0 to 10 loop
                if atual(i) /= ultimo(i) then
                    sujo(i) <= '1';
                end if;
            end loop;
            -- (b) varredura periodica
            if tick_ms = '1' then
                if cont_var >= G_VARREDURA_MS - 1 then
                    cont_var <= 0;
                    sujo     <= (others => '1');
                    var_pend <= '1';
                else
                    cont_var <= cont_var + 1;
                end if;
            end if;
            -- contador do timeout (zerado a cada troca de estado)
            if tick_ms = '1' and cont_to <= G_TIMEOUT_MS then
                cont_to <= cont_to + 1;
            end if;

            case tx is
                when OCIOSO =>
                    esp_req <= '0';
                    achou := false;
                    for i in 0 to 10 loop
                        if not achou and sujo(i) = '1' then
                            achou     := true;
                            tx_end    <= std_logic_vector(to_unsigned(i, 4));
                            tx_val    <= atual(i);
                            ultimo(i) <= atual(i);
                            sujo(i)   <= '0';
                        end if;
                    end loop;
                    if achou then
                        tx <= N1_DADO;
                    elsif var_pend = '1' then
                        tx_end <= "1111";               -- 15 = fim da varredura
                        tx_val <= std_logic_vector(var_seq);
                        tx     <= N1_DADO;
                    end if;

                when N1_DADO =>                         -- endereco no barramento
                    esp_dados <= tx_end; esp_inicio <= '1';
                    cont_to <= 0; tx <= N1_REQ;
                when N1_REQ =>
                    esp_req <= '1';
                    if a2 = '1' then esp_req <= '0'; cont_to <= 0; tx <= N1_SOLTA;
                    elsif cont_to > G_TIMEOUT_MS then tx <= ABORTA; end if;
                when N1_SOLTA =>
                    if a2 = '0' then tx <= N2_DADO;
                    elsif cont_to > G_TIMEOUT_MS then tx <= ABORTA; end if;

                when N2_DADO =>                         -- valor no barramento
                    esp_dados <= tx_val; esp_inicio <= '0';
                    cont_to <= 0; tx <= N2_REQ;
                when N2_REQ =>
                    esp_req <= '1';
                    if a2 = '1' then esp_req <= '0'; cont_to <= 0; tx <= N2_SOLTA;
                    elsif cont_to > G_TIMEOUT_MS then tx <= ABORTA; end if;
                when N2_SOLTA =>
                    if a2 = '0' then tx <= FIM;
                    elsif cont_to > G_TIMEOUT_MS then tx <= ABORTA; end if;

                when FIM =>
                    if tx_end = "1111" then
                        var_pend <= '0';
                        var_seq  <= var_seq + 1;
                        varredura_ok <= '1';
                    end if;
                    tx <= OCIOSO;

                when ABORTA =>                          -- ESP nao respondeu: reenvia depois
                    esp_req <= '0'; esp_inicio <= '0';
                    if tx_end /= "1111" then
                        sujo(to_integer(unsigned(tx_end))) <= '1';
                    end if;
                    tx <= OCIOSO;
            end case;
        end if;
    end if;
end process;

---------------------------------------------------------------- comandos e arme
process(clk)
begin
    if rising_edge(clk) then
        ack_out <= '0';
        if rst = '1' then
            cmd <= C_OCIOSO; seg_reg <= '0'; sw_ant <= sw_armar;
            iso_reg <= (others => '0'); disp_reg <= '0'; cont_as <= 0;
            esp_cmd_ack <= '0'; esp_cmd_ok <= '0';
        else
            -- chave SW0: so as bordas contam
            sw_ant <= sw_armar;
            if sw_armar = '1' and sw_ant = '0' and desarmada = '1' and prontas = '1' then
                seg_reg <= '1';
            elsif sw_armar = '0' and sw_ant = '1' then
                seg_reg <= '0';
            end if;

            -- DISPARAR vale ate o desarme
            if seg_reg = '0' then
                disp_reg <= '0';
            end if;

            case cmd is
                when C_OCIOSO =>
                    if codigo /= "0000" then            -- primeira linha subiu
                        cont_as <= 0; cmd <= C_ASSENTA;
                    end if;
                when C_ASSENTA =>                       -- espera as outras linhas do codigo
                    if tick_ms = '1' then
                        cont_as <= cont_as + 1;
                    end if;
                    if codigo = "0000" then             -- foi so um ruido
                        cmd <= C_OCIOSO;
                    elsif cont_as >= G_ASSENTA_MS then
                        esp_cmd_ok <= '0';              -- padrao: recusado
                        case codigo is
                            when "0010" =>              -- DESARMAR: sempre aceito
                                seg_reg <= '0'; disp_reg <= '0'; esp_cmd_ok <= '1';
                            when "0001" =>              -- ARMAR
                                if desarmada = '1' and prontas = '1' then
                                    seg_reg <= '1'; esp_cmd_ok <= '1';
                                end if;
                            when "0100" =>              -- RECONHECER
                                if desarmada = '1' then
                                    ack_out <= '1'; esp_cmd_ok <= '1';
                                end if;
                            when "0111" =>              -- DISPARAR (IA): so armada
                                if central_armada = '1' and seg_reg = '1' then
                                    disp_reg <= '1'; esp_cmd_ok <= '1';
                                end if;
                            when "1000" | "1001" | "1010" | "1011" =>   -- REATIVAR zona
                                iso_reg(to_integer(unsigned(codigo(1 downto 0))) + 1) <= '0';
                                esp_cmd_ok <= '1';
                            when "1100" | "1101" | "1110" | "1111" =>   -- ISOLAR zona
                                iso_reg(to_integer(unsigned(codigo(1 downto 0))) + 1) <= '1';
                                esp_cmd_ok <= '1';
                            when others =>              -- codigo invalido
                                null;
                        end case;
                        esp_cmd_ack <= '1'; cmd <= C_ESPERA;
                    end if;
                when C_ESPERA =>                        -- espera a ESP soltar as linhas
                    if codigo = "0000" then
                        esp_cmd_ack <= '0'; cmd <= C_OCIOSO;
                    end if;
            end case;
        end if;
    end if;
end process;

seg_out     <= seg_reg;
iso_out     <= iso_reg;
dispara_out <= disp_reg;

end Behavioral;
