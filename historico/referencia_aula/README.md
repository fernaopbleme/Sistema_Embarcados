# mef_zona no estilo da aula (primeira versão, Fernão)

Primeira versão da MEF de zona, escrita no molde da `unidade_controle` do professor (clocks defasados
`clk1/clk2/clk3` do `atrasador`). Ela passou nos 16 casos do `tb_mef_zona.vhd` desta pasta.

Na integração, a equipe adotou a `mef_zona` do Leonardo (`fpga/src/mef_zona.vhd`), que segue a mesma
tabela de estados e acrescenta o diagnóstico (aquecimento dos sensores), o reconhecimento com teste
válido e o Tcorr selecionável. Esta versão fica aqui só como referência de estudo e **não entra no
projeto do Vivado** (o nome da entidade é o mesmo).
