#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
SDKCONFIG_FILE="$REPO_ROOT/firmware/sdkconfig"
ENV_LOCAL_FILE="$REPO_ROOT/.env.local"
BACKEND_PORT="${ENERGYGUARD_BACKEND_PORT:-8081}"

is_valid_ipv4() {
    local ip="$1"
    [[ "$ip" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]] || return 1
    [[ "$ip" != 127.* ]] || return 1
    return 0
}

is_ignored_iface() {
    local iface="$1"
    [[ "$iface" =~ ^(lo|docker[0-9]*|br-.*|veth.*|virbr.*|tun.*|tap.*|wg.*|tailscale.*|ppp.*|vmnet.*|vboxnet.*)$ ]]
}

detect_local_ip() {
    local iface ip

    # 1. Prioriza interfaces Wi-Fi ativas (wl*)
    while read -r _ iface _ addr _; do
        ip="${addr%%/*}"
        if [[ "$iface" == wl* ]] && ! is_ignored_iface "$iface" && is_valid_ipv4 "$ip"; then
            echo "$ip|$iface"
            return 0
        fi
    done < <(ip -4 -o addr show scope global up 2>/dev/null || true)

    # 2. Fallback para a rota padrão (ex: Ethernet), desde que não seja interface virtual/VPN
    local route_line
    route_line="$(ip -4 route get 1.1.1.1 2>/dev/null | head -n1 || true)"
    if [[ -n "$route_line" ]]; then
        iface="$(awk '{for(i=1;i<=NF;i++) if($i=="dev") print $(i+1)}' <<< "$route_line")"
        ip="$(awk '{for(i=1;i<=NF;i++) if($i=="src") print $(i+1)}' <<< "$route_line")"
        if [[ -n "$iface" && -n "$ip" ]] && ! is_ignored_iface "$iface" && is_valid_ipv4 "$ip"; then
            echo "$ip|$iface"
            return 0
        fi
    fi

    # 3. Último fallback: qualquer interface física global UP
    while read -r _ iface _ addr _; do
        ip="${addr%%/*}"
        if ! is_ignored_iface "$iface" && is_valid_ipv4 "$ip"; then
            echo "$ip|$iface"
            return 0
        fi
    done < <(ip -4 -o addr show scope global up 2>/dev/null || true)

    return 1
}

MANUAL_IP=""
if [[ "${1:-}" == "--ip" && -n "${2:-}" ]]; then
    MANUAL_IP="$2"
elif [[ -n "${ENERGYGUARD_HOST_IP:-}" ]]; then
    MANUAL_IP="$ENERGYGUARD_HOST_IP"
elif [[ -f "$ENV_LOCAL_FILE" ]]; then
    # Carrega override manual se definido em .env.local
    ENV_IP="$(grep -E '^ENERGYGUARD_HOST_IP=' "$ENV_LOCAL_FILE" | tail -n1 | cut -d'=' -f2- | tr -d '"' | tr -d "'" | xargs || true)"
    if [[ -n "$ENV_IP" ]]; then
        MANUAL_IP="$ENV_IP"
    fi
fi

DETECTED_IFACE="manual"
if [[ -n "$MANUAL_IP" ]]; then
    if ! is_valid_ipv4 "$MANUAL_IP"; then
        echo "❌ IP manual inválido: '$MANUAL_IP'" >&2
        exit 1
    fi
    HOST_IP="$MANUAL_IP"
else
    if ! RESULT="$(detect_local_ip)"; then
        echo "❌ Não foi possível detectar automaticamente o IPv4 local (Wi-Fi/Ethernet)." >&2
        echo "   Verifique sua conexão ou informe manualmente via:" >&2
        echo "   ENERGYGUARD_HOST_IP=192.168.x.x $0" >&2
        exit 1
    fi
    HOST_IP="${RESULT%%|*}"
    DETECTED_IFACE="${RESULT##*|}"
fi

TARGET_URL="http://${HOST_IP}:${BACKEND_PORT}/api/v1/telemetry"

if [[ -f "$SDKCONFIG_FILE" ]]; then
    CURRENT_URL="$(grep -E '^CONFIG_BACKEND_TELEMETRY_URL=' "$SDKCONFIG_FILE" | cut -d'=' -f2- | tr -d '"' || true)"
    if [[ "$CURRENT_URL" != "$TARGET_URL" ]]; then
        sed -i "s|^CONFIG_BACKEND_TELEMETRY_URL=.*|CONFIG_BACKEND_TELEMETRY_URL=\"${TARGET_URL}\"|" "$SDKCONFIG_FILE"
        echo "✅ Firmware sdkconfig atualizado: CONFIG_BACKEND_TELEMETRY_URL=\"$TARGET_URL\" (interface: $DETECTED_IFACE)"
    else
        echo "ℹ️  Firmware sdkconfig já está configurado para: $TARGET_URL (interface: $DETECTED_IFACE)"
    fi
else
    echo "⚠️  Arquivo $SDKCONFIG_FILE não encontrado." >&2
fi

echo "$HOST_IP"

