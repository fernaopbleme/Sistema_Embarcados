# Backend numa VM Linux (opcional)

> **Não é mais o caminho principal.** A Azure for Students ficou sem crédito, então o backend foi para
> Edge Functions do Supabase (`backend/supabase/README.md`), sem servidor e sem cartão. Este guia vale
> para qualquer VM Ubuntu (Azure, colega, Raspberry Pi) se um dia for preciso rodar a ponte em Python.

A ponte não é um site: é um programa que fica conectado ao broker 24 horas. Por isso ela roda numa
**máquina virtual** pequena (Ubuntu, tamanho **B1s**), que a conta *Azure for Students* oferece de graça
por 12 meses (750 horas por mês, o suficiente para ficar ligada o tempo todo). A VM fica só com a porta
SSH aberta: a ponte só faz conexões de saída (EMQX, Supabase, ntfy), não recebe nenhuma.

## 1. Conta
Em azure.microsoft.com/free/students, entre com o e-mail do Mackenzie. Não pede cartão.

## 2. Criar a VM
Portal da Azure > **Máquinas virtuais > Criar > Máquina virtual do Azure**:

| Campo | Valor |
|---|---|
| Grupo de recursos | novo: `g4-alarme` |
| Nome | `g4-ponte` |
| Região | a que o portal aceitar (a conta de estudante libera só algumas) |
| Imagem | **Ubuntu Server 24.04 LTS** |
| Tamanho | **Standard_B1s** (aparece como "elegível para serviços gratuitos") |
| Autenticação | **Chave pública SSH**, usuário `azureuser`, gerar novo par de chaves |
| Portas de entrada | só **SSH (22)** |

Em **Examinar + criar > Criar**, baixe a chave `.pem` quando o portal pedir. Ela só é oferecida uma vez.

## 3. Entrar na VM (Terminal do Mac)
```bash
mv ~/Downloads/g4-ponte_key.pem ~/.ssh/ && chmod 400 ~/.ssh/g4-ponte_key.pem
ssh -i ~/.ssh/g4-ponte_key.pem azureuser@IP_PUBLICO_DA_VM
```
O IP público aparece na página da VM.

## 4. Instalar a ponte (já dentro da VM)
```bash
curl -O https://raw.githubusercontent.com/fernaopbleme/Sistema_Embarcados/main/projeto_G4/backend/deploy/instalar_ponte.sh
bash instalar_ponte.sh
```
Na primeira vez, o script para e pede o `.env`. Crie com `nano ~/Sistema_Embarcados/projeto_G4/.env`, cole
as linhas do `.env` do Mac (`MQTT_*`, `BACKEND_MQTT_*`, `SUPABASE_*`, `NTFY_*`), salve (Ctrl+O, Enter,
Ctrl+X) e rode `bash instalar_ponte.sh` de novo. As linhas `SIM_*` não são usadas na VM.

## 5. Conferir
```bash
journalctl -u g4-ponte -f      # log ao vivo (Ctrl+C sai; a ponte continua rodando)
```
Deve aparecer "conectado ao broker". A partir daí, **pare a ponte do Mac**: duas pontes ao mesmo tempo
enviariam cada comando duas vezes.

## Atualizar depois de mudar o código
```bash
cd ~/Sistema_Embarcados && git pull && sudo systemctl restart g4-ponte
```
