#!/bin/bash
# instalar_ponte.sh - Grupo G4
# Roda NA VM da Azure (Ubuntu), uma vez:   bash instalar_ponte.sh
# Baixa o repositorio, cria o ambiente Python e instala a ponte como servico.
set -e
cd ~
sudo apt-get update -qq
sudo apt-get install -y -qq git python3-venv

if [ ! -d Sistema_Embarcados ]; then
    git clone https://github.com/fernaopbleme/Sistema_Embarcados.git
else
    git -C Sistema_Embarcados pull
fi
cd Sistema_Embarcados/projeto_G4

python3 -m venv .venv
.venv/bin/pip install -q -r backend/ponte/requirements.txt

if [ ! -f .env ]; then
    echo
    echo ">> Falta o .env. Crie com:  nano ~/Sistema_Embarcados/projeto_G4/.env"
    echo ">> (cole as linhas do .env do Mac: MQTT_*, BACKEND_MQTT_*, SUPABASE_*, NTFY_*)"
    echo ">> e rode este script de novo."
    exit 1
fi
chmod 600 .env

sudo cp backend/deploy/g4-ponte.service /etc/systemd/system/g4-ponte.service
sudo systemctl daemon-reload
sudo systemctl enable --now g4-ponte
sleep 3
sudo systemctl status g4-ponte --no-pager | head -15
echo
echo "Pronto. Log ao vivo:  journalctl -u g4-ponte -f"
