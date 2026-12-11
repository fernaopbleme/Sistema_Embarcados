#!/usr/bin/env bash
# gerar_bin_unico.sh — G4
# Compila a ponte (esp32/ponte_nuvem_g4) e junta tudo num arquivo só (esp32/g4_esp32_completo.bin),
# para gravar a ESP32 de qualquer computador pelo navegador (Chrome/Edge), sem instalar nada:
#   https://espressif.github.io/esptool-js/  > Connect > endereço 0x0 > escolha o .bin > Program
#
# Uso (da raiz do repositório, com o secrets.h já criado):   bash esp32/gerar_bin_unico.sh
# Precisa: pip install platformio esptool
# ATENÇÃO: o .bin tem a senha do Wi-Fi e do MQTT dentro. Não suba para o GitHub (.gitignore)
# nem mande em grupo.
set -euo pipefail
cd "$(dirname "$0")"

[ -f ponte_nuvem_g4/secrets.h ] || { echo "Falta ponte_nuvem_g4/secrets.h (rode: python3 esp32/gerar_secrets.py)"; exit 1; }

pio run -d ponte_nuvem_g4 -e atual
B=ponte_nuvem_g4/.pio/build/atual
APP0=$(find "${PLATFORMIO_CORE_DIR:-$HOME/.platformio}/packages" -path "*framework-arduinoespressif32*" -name boot_app0.bin | head -1)
[ -n "$APP0" ] || { echo "Não achei o boot_app0.bin do framework Arduino"; exit 1; }

python3 -m esptool --chip esp32 merge_bin -o g4_esp32_completo.bin \
  --flash_mode dio --flash_freq 40m --flash_size 4MB \
  0x1000 "$B/bootloader.bin" 0x8000 "$B/partitions.bin" 0xe000 "$APP0" 0x10000 "$B/firmware.bin"

echo
echo "Pronto: $(pwd)/g4_esp32_completo.bin ($(wc -c < g4_esp32_completo.bin) bytes)"
echo "Grave no endereço 0x0 pelo https://espressif.github.io/esptool-js/"
