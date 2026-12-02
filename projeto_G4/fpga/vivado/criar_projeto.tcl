# criar_projeto.tcl - Grupo G4
# Cria o projeto do Vivado (2018.2 ou mais novo) com a central integrada.
# Uso: abra o Vivado > Tools > Run Tcl Script... > escolha este arquivo.
#      (ou no terminal: vivado -mode batch -source fpga/vivado/criar_projeto.tcl)
# O projeto fica FORA do repositorio (pasta vivado_central_g4 ao lado de projeto_G4)
# e usa os arquivos do repositorio sem copiar: editou no repo, o Vivado ve.

set fpga  [file normalize [file join [file dirname [info script]] ..]]
set saida [file normalize [file join $fpga .. .. vivado_central_g4]]

create_project central_g4 $saida -part xc7a35tcpg236-1 -force

# fontes do projeto integrado (fpga/src)
add_files -norecurse [glob [file join $fpga src *.vhd]]
set_property top central_g4_top [current_fileset]

# pinos
add_files -fileset constrs_1 -norecurse [file join $fpga constraints central_g4.xdc]

# simulacao
add_files -fileset sim_1 -norecurse [list [file join $fpga sim tb_central_g4.vhd] \
                                          [file join $fpga sim tb_mef_zona.vhd]]
set_property file_type {VHDL 2008} [get_files -of_objects [get_filesets sim_1] *.vhd]
set_property top tb_central_g4 [get_filesets sim_1]
set_property -name {xsim.simulate.runtime} -value {40ms} -objects [get_filesets sim_1]

update_compile_order -fileset sources_1
puts "Projeto criado em $saida"
puts "Proximos passos: Run Synthesis > Run Implementation > Generate Bitstream."
puts "Para ver o diagrama de blocos: Open Elaborated Design > Schematic."
