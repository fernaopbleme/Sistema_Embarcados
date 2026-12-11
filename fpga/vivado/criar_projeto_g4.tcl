# criar_projeto_g4.tcl - Grupo G4
# Cria o projeto COMPLETO do Vivado (2018.2 ou mais novo): as 4 zonas, a mef_central v2, o
# display e a interface com a ESP32, num top em VHDL (src/top_g4.vhd). Sem block design e sem
# importar projeto de zona: nada de bloco quebrado.
#
# Uso: Vivado > Tools > Run Tcl Script... > escolha este arquivo.
#      (terminal: vivado -mode batch -source criar_projeto_g4.tcl)
# O script cria o projeto e ja manda gerar o bitstream. Espere aparecer
# "Bitstream Generation successfully completed" e use Open Hardware Manager > Program Device.
#
# O projeto fica em <pasta do repositorio>/vivado_g4 (fora do Git) e usa os arquivos do
# repositorio sem copiar: editou em fpga/src, o Vivado ve.
# Alem do .bit, gera o .bin para gravar na flash da placa (funciona sem computador).

set g4    [file normalize [file join [file dirname [info script]] ..]]
set saida [file normalize [file join $g4 .. vivado_g4]]

create_project g4_completo $saida -part xc7a35tcpg236-1 -force
set_property target_language VHDL [current_project]

# fontes (todas em VHDL-93, como o Vivado 2018 le por padrao)
add_files -norecurse [glob [file join $g4 src *.vhd]]
set_property top top_g4 [current_fileset]

# pinos: um Pmod por zona, atuadores no JXADC, ESP32 no JB/JC (tabela em fpga/README.md)
add_files -fileset constrs_1 -norecurse [file join $g4 constraints pinos_g4.xdc]

# simulacao: a ESP32 da ponte conversando com o top (Run Behavioral Simulation;
# no Tcl Console deve aparecer "FIM: 0 erro(s)")
add_files -fileset sim_1 -norecurse [file join $g4 sim tb_ponte.vhd]
set_property top tb_ponte [get_filesets sim_1]
set_property -name {xsim.simulate.runtime} -value {10ms} -objects [get_filesets sim_1]

update_compile_order -fileset sources_1
update_compile_order -fileset sim_1

# sintese + implementacao + bitstream (.bit para gravar pelo cabo e .bin para a flash QSPI)
set_property STEPS.WRITE_BITSTREAM.ARGS.BIN_FILE true [get_runs impl_1]
launch_runs impl_1 -to_step write_bitstream -jobs 4
if {[catch {set modo $rdi::mode}]} { set modo gui }
if {$modo eq "batch"} {
    wait_on_run impl_1
    puts "Bitstream: $saida/g4_completo.runs/impl_1/top_g4.bit (e top_g4.bin para a flash)"
}

puts "Projeto criado em $saida"
puts "Gerando o bitstream (5 a 15 min). Quando terminar: Open Hardware Manager > Program Device."
