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
# O projeto fica em Sistema_Embarcados-main/vivado_g4 e usa os arquivos do repositorio sem
# copiar: editou em projeto_G4/fpga/project_G4/src, o Vivado ve.

set g4 [file normalize [file join [file dirname [info script]] ..]]

# Pasta do projeto: Sistema_Embarcados-main/vivado_g4, ou a que estiver em "destino"
# (no Tcl Console: set destino C:/Users/Public/vivado_g4  e depois o source deste arquivo).
# Se nao der para gravar ali (zip aberto sem extrair, pasta protegida, raiz do C:, OneDrive),
# tenta C:/Users/Public/vivado_g4 e depois a pasta TEMP do usuario.
proc g4_gravavel {d} {
    if {[catch {file mkdir $d}]} { return 0 }
    set t [file join $d .teste_g4]
    if {[catch {set f [open $t w]; close $f; file delete -force $t}]} { return 0 }
    return 1
}
if {[info exists destino]} {
    set saida [file normalize $destino]
} else {
    set saida [file normalize [file join $g4 .. .. .. vivado_g4]]
}
if {[string match "*.zip*" $g4]} {
    puts "AVISO: o script parece estar dentro do zip. Extraia o zip (Extrair tudo) antes."
}
if {![g4_gravavel $saida]} {
    puts "Nao deu para gravar em $saida"
    set saida ""
    set alternativas [list C:/Users/Public/vivado_g4]
    if {[info exists ::env(TEMP)]} { lappend alternativas [file join $::env(TEMP) vivado_g4] }
    foreach alt $alternativas {
        if {[g4_gravavel $alt]} { set saida [file normalize $alt]; break }
    }
    if {$saida eq ""} { error "Nenhuma pasta gravavel encontrada. Rode: set destino C:/alguma/pasta/sua  e o source de novo." }
}
puts "Criando o projeto em $saida"

create_project g4_completo $saida -part xc7a35tcpg236-1 -force
set_property target_language VHDL [current_project]

# fontes (todas em VHDL-93, como o Vivado 2018 le por padrao)
add_files -norecurse [glob [file join $g4 src *.vhd]]
set_property top top_g4 [current_fileset]

# pinos: sensores no JA, ESP32 no JB/JC (os mesmos do block design)
add_files -fileset constrs_1 -norecurse [file join $g4 constraints pino_teste2.xdc]

# simulacao: a ESP32 da ponte conversando com o top (Run Behavioral Simulation;
# no Tcl Console deve aparecer "FIM: 0 erro(s)")
add_files -fileset sim_1 -norecurse [file join $g4 sim tb_ponte.vhd]
set_property top tb_ponte [get_filesets sim_1]
set_property -name {xsim.simulate.runtime} -value {10ms} -objects [get_filesets sim_1]

update_compile_order -fileset sources_1
update_compile_order -fileset sim_1

# sintese + implementacao + bitstream
launch_runs impl_1 -to_step write_bitstream -jobs 4
if {[catch {set modo $rdi::mode}]} { set modo gui }
if {$modo eq "batch"} {
    wait_on_run impl_1
    puts "Bitstream: $saida/g4_completo.runs/impl_1/top_g4.bit"
}

puts "Projeto criado em $saida"
puts "Gerando o bitstream (5 a 15 min). Quando terminar: Open Hardware Manager > Program Device."
