# Projeto G4 - adiciona 2 saidas para a ESP32 no block design (Vivado 2018.2)
# Uso: com o project_G4 aberto, no Tcl Console:
#   source C:/caminho/para/add_fios_esp.tcl
# Depois substitua o pino_teste2.xdc pelo novo (ou cole as 4 linhas no final)
# e rode Generate Bitstream.

open_bd_design [get_files design_1.bd]

create_bd_port -dir O esp_armada
create_bd_port -dir O esp_disparo

# Liga as portas novas nas redes que ja existem (nao mexe em nada mais)
connect_bd_net -net mef_central_0_seg_out [get_bd_ports esp_armada]
connect_bd_net -net mef_central_0_sirene  [get_bd_ports esp_disparo]

validate_bd_design
save_bd_design

# Regera o wrapper com as 2 portas novas
make_wrapper -files [get_files design_1.bd] -top -force
generate_target all [get_files design_1.bd]
puts "OK: portas esp_armada e esp_disparo criadas. Agora: Generate Bitstream."
