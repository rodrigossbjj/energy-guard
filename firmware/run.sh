#!/usr/bin/env bash
set -e

# Carrega ambiente ESP-IDF se ainda não estiver ativo na sessão
if [ -z "$IDF_PATH" ]; then
    source ~/.espressif/v6.1/esp-idf/export.sh > /dev/null 2>&1
fi

NO_MONITOR=false
PORT=""
for arg in "$@"; do
    case "$arg" in
        --no-monitor)
            NO_MONITOR=true
            ;;
        *)
            if [ -z "$PORT" ]; then
                PORT="$arg"
            fi
            ;;
    esac
done
PORT="${PORT:-/dev/ttyUSB0}"

# Detecta e centraliza o IP local da máquina no sdkconfig antes de compilar
"$(dirname "$0")/../scripts/configure-local-ip.sh"

echo "🚀 Compilando e gravando firmware no ESP32 ($PORT)..."
if ! idf.py -p "$PORT" -b 115200 flash; then
    echo "⚠️  Flash padrão falhou; tentando novamente com --no-stub..."
    idf.py build
    (cd build && esptool --chip esp32 -p "$PORT" -b 115200 --no-stub --before=default-reset --after=hard-reset write-flash --flash-mode dio --flash-freq 40m --flash-size 2MB 0x1000 bootloader/bootloader.bin 0x8000 partition_table/partition-table.bin 0x10000 energy_guard_firmware.bin)
fi

if [ "$NO_MONITOR" = false ]; then
    idf.py -p "$PORT" monitor
fi
