-- Copia do block design do project_G4 para simulacao (tempos encurtados).
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity top_sim is
    Generic ( G_TICK : positive := 100 );       -- 1 "ms" = 100 ciclos na simulacao
    Port ( clk, rst : in STD_LOGIC;
           en_zonas : in STD_LOGIC_VECTOR(3 downto 0);
           zona_sel : in STD_LOGIC_VECTOR(1 downto 0);
           teste_in, forca_a_in, forca_b_in, falha_inj_in, tcorr_sel : in STD_LOGIC;
           atraso_sel : in STD_LOGIC_VECTOR(1 downto 0);
           btn_arm_toggle, btn_ack : in STD_LOGIC;
           pir, vib, mic, reed, toq, opt, forca, hc_echo : in STD_LOGIC;
           hc_trig : out STD_LOGIC;
           led_al, led_deg : out STD_LOGIC_VECTOR(3 downto 0);
           sirene, contramedida_1, contramedida_2 : out STD_LOGIC;
           esp_arm_req, esp_disarm_req, esp_heartbeat, esp_ack : in STD_LOGIC;
           esp_cmd_ack, esp_cmd_ok, esp_rst_en, esp_req : out STD_LOGIC;
           esp_dados : out STD_LOGIC_VECTOR(3 downto 0);
           esp_armada, esp_disparo, esp_modo_deg : out STD_LOGIC;
           ea1, ea2, ea3, ea4 : out STD_LOGIC_VECTOR(2 downto 0) );
end top_sim;

architecture sim of top_sim is
    signal tick, seg, ack, sir : std_logic;
    signal al_z, deg_z, teste_z, fa_z, fb_z, fi_z : std_logic_vector(3 downto 0);
    signal e1, e2, e3, e4 : std_logic_vector(2 downto 0);
    signal d_arm, d_al, d_deg : std_logic;
    signal d_zn : std_logic_vector(3 downto 0);
    signal d_ea : std_logic_vector(2 downto 0);
begin
    t: entity work.tick_1ms generic map (G_DIVISOR => G_TICK) port map (clk, rst, tick);

    z1: entity work.zona1
        generic map (G_DIAG_MS => 5, G_FILTRO_PIR => 10, G_FILTRO_VIB => 10, G_HOLD_VIB_MS => 2,
                     G_TRAV_PIR_MS => 60_000, G_TRAV_VIB_MS => 10_000, G_INVERTE_VIB => false)
        port map (clk, rst, tick, pir, vib, seg, en_zonas(0), teste_z(0), fa_z(0), fb_z(0), fi_z(0),
                  ack, tcorr_sel, al_z(0), deg_z(0), e1);
    z2: entity work.zona2
        generic map (G_DIAG_MS => 5, G_FILTRO_MIC => 10, G_FILTRO_REED => 10, G_HOLD_MIC_MS => 2,
                     G_HOLD_REED_MS => 2, G_TRAV_MIC_MS => 10_000, G_TRAV_REED_MS => 30_000,
                     G_INVERTE_MIC => false, G_INVERTE_REED => false)
        port map (clk, rst, tick, mic, reed, seg, en_zonas(1), teste_z(1), fa_z(1), fb_z(1), fi_z(1),
                  ack, tcorr_sel, al_z(1), deg_z(1), e2);
    z3: entity work.zona3
        generic map (G_DIAG_MS => 5, G_FILTRO_TOQ => 10, G_FILTRO_OPT => 10, G_HOLD_TOQ_MS => 2,
                     G_HOLD_OPT_MS => 2, G_TRAV_TOQ_MS => 30_000, G_TRAV_OPT_MS => 10_000,
                     G_INVERTE_TOQ => false, G_INVERTE_OPT => false)
        port map (clk, rst, tick, toq, opt, seg, en_zonas(2), teste_z(2), fa_z(2), fb_z(2), fi_z(2),
                  ack, tcorr_sel, al_z(2), deg_z(2), e3);
    z4: entity work.zona4
        generic map (G_DIAG_MS => 5, G_FILTRO_FORCA => 10, G_HOLD_FORCA => 2, G_TRAV_FORCA => 30_000,
                     G_INVERTE_F => false)
        port map (clk, rst, tick, forca, hc_echo, hc_trig, seg, en_zonas(3), teste_z(3), fa_z(3), fb_z(3),
                  fi_z(3), ack, tcorr_sel, al_z(3), deg_z(3), e4);

    c: entity work.mef_central
        port map (clk => clk, rst => rst, tick_ms => tick,
                  btn_arm_toggle => btn_arm_toggle, btn_ack => btn_ack, zona_sel => zona_sel,
                  teste_in => teste_in, forca_a_in => forca_a_in, forca_b_in => forca_b_in,
                  falha_inj_in => falha_inj_in, atraso_sel => atraso_sel,
                  al_z => al_z, deg_z => deg_z, ea_z1 => e1, ea_z2 => e2, ea_z3 => e3, ea_z4 => e4,
                  seg_out => seg, ack_out => ack, teste_z => teste_z, forca_a_z => fa_z,
                  forca_b_z => fb_z, falha_inj_z => fi_z,
                  sirene => sir, contramedida_1 => contramedida_1, contramedida_2 => contramedida_2,
                  disp_armada => d_arm, disp_al => d_al, disp_deg => d_deg,
                  disp_zona_num => d_zn, disp_ea => d_ea,
                  esp_arm_req => esp_arm_req, esp_disarm_req => esp_disarm_req,
                  esp_heartbeat => esp_heartbeat, esp_ack => esp_ack,
                  esp_cmd_ack => esp_cmd_ack, esp_cmd_ok => esp_cmd_ok, esp_rst_en => esp_rst_en,
                  esp_req => esp_req, esp_dados => esp_dados);

    led_al <= al_z; led_deg <= deg_z; sirene <= sir;
    esp_armada <= seg; esp_disparo <= sir;
    esp_modo_deg <= deg_z(0) or deg_z(1) or deg_z(2) or deg_z(3);
    ea1 <= e1; ea2 <= e2; ea3 <= e3; ea4 <= e4;
end sim;
