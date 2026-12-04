#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
CONTAINER_NAME="energyguard-postgres"
PG_PORT="${ENERGYGUARD_PG_PORT:-5433}"
BACKEND_PORT="${ENERGYGUARD_BACKEND_PORT:-8081}"
BACKEND_LOG="$REPO_ROOT/backend.log"
MOBILE_LOG="$REPO_ROOT/mobile.log"
ESP32_LOG="$REPO_ROOT/esp32.log"

SKIP_FIRMWARE=false
SKIP_MOBILE=false
NO_ESP_MONITOR=false
ESP32_PORT="${ENERGYGUARD_ESP32_PORT:-}"
MOBILE_DEVICE="${ENERGYGUARD_MOBILE_DEVICE:-}"
MANUAL_IP=""
BACKEND_PID=""
MOBILE_PID=""

usage() {
    cat <<EOF
Uso: $(basename "$0") [opções]

Inicializa o ambiente completo da apresentação:
  1. Detecta o IP local e atualiza o firmware/sdkconfig
  2. Compila e grava o firmware no ESP32 (se conectado)
  3. Sobe o PostgreSQL (Docker) e o Backend Spring Boot (em background)
  4. Inicia o App Mobile (Flutter) apontando para o IP local do backend

Opções:
  --ip <IP>           Força manualmente o IP local do backend
  --port <TTY>        Porta serial do ESP32 (ex: /dev/ttyUSB0 ou /dev/ttyACM0)
  --device <ID>       Dispositivo Flutter alvo (ex: chrome, linux, <id-android>)
  --skip-firmware     Pula a etapa de gravação do firmware no ESP32
  --skip-mobile       Inicia apenas PostgreSQL + Backend (sem abrir o app Flutter)
  --no-esp-monitor    Não abre o monitor serial do ESP32 após gravar
  -h, --help          Mostra esta ajuda
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --ip)
            MANUAL_IP="${2:-}"
            shift 2
            ;;
        --port)
            ESP32_PORT="${2:-}"
            shift 2
            ;;
        --device)
            MOBILE_DEVICE="${2:-}"
            shift 2
            ;;
        --skip-firmware)
            SKIP_FIRMWARE=true
            shift
            ;;
        --skip-mobile)
            SKIP_MOBILE=true
            shift
            ;;
        --no-esp-monitor)
            NO_ESP_MONITOR=true
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            echo "❌ Opção desconhecida: $1" >&2
            usage >&2
            exit 1
            ;;
    esac
done

cleanup() {
    if [[ -n "$MOBILE_PID" ]]; then
        if kill -0 "$MOBILE_PID" 2>/dev/null; then
            echo ""
            echo "🛑 Encerrando App Mobile (PID $MOBILE_PID)..."
            kill "$MOBILE_PID" 2>/dev/null || true
            wait "$MOBILE_PID" 2>/dev/null || true
        elif [[ -f "$MOBILE_LOG" ]]; then
            echo ""
            echo "⚠️  App Mobile encerrou antes do esperado. Últimas linhas de $MOBILE_LOG:" >&2
            tail -n 20 "$MOBILE_LOG" >&2 || true
        fi
    fi
    if [[ -n "$BACKEND_PID" ]] && kill -0 "$BACKEND_PID" 2>/dev/null; then
        echo ""
        echo "🛑 Encerrando Backend (PID $BACKEND_PID)..."
        kill "$BACKEND_PID" 2>/dev/null || true
        wait "$BACKEND_PID" 2>/dev/null || true
    fi
}
trap cleanup EXIT INT TERM

detect_esp32_port() {
    if [[ -n "$ESP32_PORT" ]]; then
        [[ -e "$ESP32_PORT" ]] && echo "$ESP32_PORT" && return 0
        return 1
    fi
    for candidate in /dev/ttyUSB0 /dev/ttyACM0 /dev/ttyUSB1 /dev/ttyACM1; do
        if [[ -e "$candidate" ]]; then
            echo "$candidate"
            return 0
        fi
    done
    return 1
}

detect_flutter_device() {
    if [[ -n "$MOBILE_DEVICE" ]]; then
        echo "$MOBILE_DEVICE"
        return 0
    fi

    if ! command -v flutter >/dev/null 2>&1; then
        return 1
    fi

    local devices_json
    devices_json="$(flutter devices --machine 2>/dev/null || true)"
    if [[ -n "$devices_json" ]] && command -v python3 >/dev/null 2>&1; then
        python3 -c '
import json, sys
try:
    devices = json.loads(sys.stdin.read())
except Exception:
    sys.exit(1)
if not devices:
    sys.exit(1)
# Prioriza celular/emulador (android/ios), depois chrome, depois linux/outros
for dev in devices:
    tp = (dev.get("targetPlatform") or "").lower()
    if tp.startswith("android") or tp.startswith("ios"):
        print(dev["id"])
        sys.exit(0)
for preferred in ("chrome", "linux"):
    for dev in devices:
        if dev.get("id") == preferred:
            print(preferred)
            sys.exit(0)
print(devices[0]["id"])
' <<< "$devices_json" && return 0
    fi

    echo "chrome"
}

echo "=================================================="
echo "  EnergyGuard — Inicialização da Apresentação"
echo "=================================================="

# 1. Detectar IP local na rede Wi-Fi e atualizar firmware/sdkconfig
if [[ -n "$MANUAL_IP" ]]; then
    HOST_IP="$("$SCRIPT_DIR/configure-local-ip.sh" --ip "$MANUAL_IP" | tail -n1)"
else
    HOST_IP="$("$SCRIPT_DIR/configure-local-ip.sh" | tail -n1)"
fi
echo "📡 IP local do notebook : $HOST_IP"
echo "🌐 Backend URL          : http://${HOST_IP}:${BACKEND_PORT}"

# 2. Compilar e gravar firmware no ESP32 (se conectado e não pulado)
DETECTED_PORT=""
if DETECTED_PORT="$(detect_esp32_port)"; then
    :
else
    DETECTED_PORT=""
fi

if [[ "$SKIP_FIRMWARE" == true ]]; then
    echo "⏭️  Etapa do firmware pulada (--skip-firmware)."
else
    if [[ -n "$DETECTED_PORT" ]]; then
        echo ""
        echo "🔌 ESP32 detectada em $DETECTED_PORT — compilando e gravando firmware..."
        (cd "$REPO_ROOT/firmware" && ./run.sh --no-monitor "$DETECTED_PORT")
        echo "✅ Firmware gravado com sucesso no ESP32!"
    else
        echo "⚠️  Nenhuma ESP32 detectada (/dev/ttyUSB* ou /dev/ttyACM*) — pulando gravação do firmware."
        echo "   (Conecte a placa e rode 'cd firmware && ./run.sh' se precisar regravar.)"
    fi
fi

# 3. Subir PostgreSQL (porta 5433 por padrão para não conflitar com Postgres local na 5432)
echo ""
if docker ps --format '{{.Names}}' | grep -qx "$CONTAINER_NAME"; then
    echo "🐘 PostgreSQL ($CONTAINER_NAME) já está em execução na porta $PG_PORT."
elif docker ps -a --format '{{.Names}}' | grep -qx "$CONTAINER_NAME"; then
    echo "🐘 Reiniciando container PostgreSQL existente ($CONTAINER_NAME)..."
    docker start "$CONTAINER_NAME" >/dev/null
else
    echo "🐘 Criando e iniciando PostgreSQL ($CONTAINER_NAME) na porta $PG_PORT..."
    docker run -d \
        --name "$CONTAINER_NAME" \
        -e POSTGRES_DB=energyguard \
        -e POSTGRES_USER=postgres \
        -e POSTGRES_PASSWORD=postgres \
        -p "${PG_PORT}:5432" \
        -v energyguard_pgdata:/var/lib/postgresql/data \
        postgres:16-alpine >/dev/null
fi

echo "⏳ Aguardando PostgreSQL aceitar conexões..."
for _ in $(seq 1 20); do
    if docker exec "$CONTAINER_NAME" pg_isready -U postgres >/dev/null 2>&1; then
        break
    fi
    sleep 1
done

# 4. Iniciar Backend Spring Boot em background e aguardar ficar pronto
echo ""
echo "🚀 Iniciando Backend Spring Boot (perfil: local)..."
echo "   Logs do backend em: $BACKEND_LOG"
(
    cd "$REPO_ROOT/backend"
    exec env \
        PORT="$BACKEND_PORT" \
        SPRING_DATASOURCE_URL="jdbc:postgresql://localhost:${PG_PORT}/energyguard" \
        ./mvnw spring-boot:run -Dspring-boot.run.profiles=local
) > "$BACKEND_LOG" 2>&1 &
BACKEND_PID=$!

echo "⏳ Aguardando Backend responder em http://localhost:${BACKEND_PORT}/api/v1/auth/config..."
BACKEND_READY=false
for _ in $(seq 1 60); do
    if ! kill -0 "$BACKEND_PID" 2>/dev/null; then
        echo "❌ Backend encerrou inesperadamente. Últimas linhas do log:" >&2
        tail -n 30 "$BACKEND_LOG" >&2 || true
        exit 1
    fi
    if curl -fsS "http://localhost:${BACKEND_PORT}/api/v1/auth/config" >/dev/null 2>&1; then
        BACKEND_READY=true
        break
    fi
    sleep 1
done

if [[ "$BACKEND_READY" != true ]]; then
    echo "⚠️  Backend ainda não respondeu após 60s (verifique $BACKEND_LOG)."
else
    echo "✅ Backend pronto em http://${HOST_IP}:${BACKEND_PORT}"
fi

echo ""
echo "📋 Resumo da Apresentação:"
echo "   • App Flutter (host) : $HOST_IP:$BACKEND_PORT"
echo "   • ESP32 Telemetria   : http://${HOST_IP}:${BACKEND_PORT}/api/v1/telemetry"
echo "   • Salas [DEMO]       : criadas automaticamente no startup (idempotente)"
echo "   • Log do Backend     : $BACKEND_LOG"
if [[ -n "$DETECTED_PORT" && "$NO_ESP_MONITOR" == false ]]; then
    echo "   • Log do ESP32       : $ESP32_LOG ($DETECTED_PORT)"
fi
echo ""

# 5. Iniciar App Mobile (Flutter) em background
if [[ "$SKIP_MOBILE" == false ]]; then
    if ! command -v flutter >/dev/null 2>&1; then
        echo "❌ Flutter não encontrado no PATH. Inicie o app manualmente em mobile/." >&2
    else
        TARGET_DEVICE="$(detect_flutter_device)"
        echo "📱 Iniciando App Mobile em background no dispositivo '$TARGET_DEVICE' (host: $HOST_IP:$BACKEND_PORT)..."
        echo "   Logs do mobile em: $MOBILE_LOG"
        (
            cd "$REPO_ROOT/mobile"
            exec flutter run -d "$TARGET_DEVICE" \
                --dart-define="BACKEND_HOST=${HOST_IP}" \
                --dart-define="BACKEND_PORT=${BACKEND_PORT}"
        ) > "$MOBILE_LOG" 2>&1 &
        MOBILE_PID=$!
    fi
else
    echo "ℹ️  Etapa do mobile pulada (--skip-mobile)."
fi

# 6. Acompanhar logs do Firmware (ESP32) no terminal principal
if [[ -n "$DETECTED_PORT" && "$NO_ESP_MONITOR" == false ]]; then
    echo ""
    echo "📟 Abrindo monitor serial do ESP32 ($DETECTED_PORT) — Ctrl+] ou Ctrl+C para encerrar tudo..."
    echo "   (Log também salvo em $ESP32_LOG)"
    echo ""
    cd "$REPO_ROOT/firmware"
    if [[ -z "${IDF_PATH:-}" ]]; then
        # shellcheck disable=SC1090
        source ~/.espressif/v6.1/esp-idf/export.sh > /dev/null 2>&1
    fi
    idf.py -p "$DETECTED_PORT" monitor | tee "$ESP32_LOG"
elif [[ -n "$MOBILE_PID" ]]; then
    echo "ℹ️  Sem ESP32 conectada para monitorar. Aguardando App Mobile e Backend (Ctrl+C para encerrar)..."
    wait "$MOBILE_PID"
else
    echo "ℹ️  Aguardando Backend (Ctrl+C para encerrar)..."
    wait "$BACKEND_PID"
fi
