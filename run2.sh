#!/usr/bin/env bash
set -o pipefail

GREEN='\033[0;32m'; YELLOW='\033[1;33m'; RED='\033[0;31m'; CYAN='\033[0;36m'; BLUE='\033[0;34m'; NC='\033[0m'
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; cd "$SCRIPT_DIR" || exit 1

# Detect Termux
IS_TERMUX=false
if [ -n "${TERMUX_VERSION:-}" ] || [[ "${PREFIX:-}" == *"com.termux"* ]]; then
    IS_TERMUX=true
fi

# run1.sh: KHONG dung systemd. Server chay nen bang nohup, theo doi bang file PID.
PID_FILE="$SCRIPT_DIR/.xray-vless.pid"
CHILD_FILE="$SCRIPT_DIR/.xray-vless.child"
LOG_FILE="$SCRIPT_DIR/xray-vless.log"

DEF_PORT_QUICK="127.0.0.1:8888"
DEF_PORT_NAMED="127.0.0.1:8888"
DEF_PORT_DIRECT="0.0.0.0:80"
LEGACY_FAKE_SNI="api24-normal-alisg.tiktokv.com#FreeTiktok,172.67.168.158#FreeVNPT"
NEW_FAKE_SNI="vega-prime.huskydg.dpdns.org#FreeMobiFone"
DEF_FAKE_SNI="$LEGACY_FAKE_SNI,$NEW_FAKE_SNI"
DEF_WS_PATH="/vless"
DEF_WS_HOST="trycloudflare.com"
DEF_TRANSPORT="websocket,xhttp"
DEF_XHTTP_MODE="auto"

RUN_MODE=""; PORT=""; UUID=""; FAKE_SNI=""; WS_PATH=""; WS_HOST=""; TUNNEL_TOKEN=""; ENABLE_WARP="false"; WEBHOOK_URL=""; TRANSPORT="websocket,xhttp"; XHTTP_MODE="auto"; COUNTRY_CODE=""; CUSTOM_DOMAIN=""; PORT_MODE="443"
DNSECH=""; TLS_PORT=""; TLS_KEY=""; TLS_PEM=""; PASSWORD=""; LOGGER_HOST="127.0.0.1"; DEBUG_MODE="false"; FRP_INFO_FORMAT="plain"
GUARD_ENABLED="true"; GUARD_MODE="enforce"; GUARD_ACTION="502"; FIREBASE_DB_URL=""; FIREBASE_PATH="vless"

header(){ echo; echo -e "${CYAN}===================================================${NC}"; echo -e "${GREEN} $1${NC}"; echo -e "${CYAN}===================================================${NC}"; }
ok(){ echo -e " ${GREEN}[OK]${NC} $1"; }
warn(){ echo -e " ${YELLOW}[!]${NC}  $1"; }
err(){ echo -e " ${RED}[ERR]${NC} $1"; }
info(){ echo -e " ${BLUE}[i]${NC}  $1"; }
setup_step(){
    echo
    echo -e "${CYAN}===================================================${NC}"
    echo -e " ${GREEN}BUOC $1${NC}  $2"
    echo -e "${CYAN}===================================================${NC}"
}
pause_next(){ echo; read -r -p " Press Enter to continue..." _; }
ask_yes_no(){ local ans hint default="${2:-y}"; [ "$default" = "y" ] && hint="Y/n" || hint="y/N"; read -r -p " $1 [$hint]: " ans; ans="${ans:-$default}"; [[ "$ans" =~ ^[Yy]$ ]]; }
ask_val(){ local prompt="$1" default="$2" ans; read -r -p " $prompt [$default]: " ans; [ -n "$ans" ] && echo "$ans" || echo "$default"; }
ask_country(){
    local ans cc
    echo -e " ${BLUE}[i]${NC}  Server country flag (optional)"
    echo -e "      Hint: VN  JP  US  SG  DE  FR  KR  HK  TW  NL  GB  AU  CA"
    read -r -p " Country code (Enter to skip) [${COUNTRY_CODE:-}]: " ans
    if [ -n "$ans" ]; then
        cc="$(printf '%s' "$ans" | tr 'a-z' 'A-Z' | tr -dc 'A-Z')"
        COUNTRY_CODE="${cc:0:2}"
    fi
    [ -n "$COUNTRY_CODE" ] && ok "Country: $COUNTRY_CODE" || info "No country flag."
}
ask_fake_sni(){
    local choice default_choice="4"
    case "$FAKE_SNI" in
        "api24-normal-alisg.tiktokv.com#FreeTiktok"|"api24-normal-alisg.tiktokv.com#Free Tiktok") default_choice="1" ;;
        "172.67.168.158#FreeVNPT"|"172.67.168.158#FreeVina Ko Nen"|"172.67.168.158#Free Vina Ko Nen") default_choice="2" ;;
        "$NEW_FAKE_SNI"|"vega-prime.huskydg.dpdns.org#Free Mobifone") default_choice="3" ;;
        "$DEF_FAKE_SNI"|"") ;;
        *) default_choice="tuy chinh" ;;
    esac
    echo -e " ${BLUE}[i]${NC}  FAKE_SNI selection:"
    echo "   1. FreeTiktok  (api24-normal-alisg.tiktokv.com)"
    echo "   2. FreeVNPT  (172.67.168.158)"
    echo "   3. FreeMobiFone (vega-prime.huskydg.dpdns.org)"
    echo "   4. Ca ba (mac dinh cho cai moi)"
    echo "   Hoac nhap gia tri FAKE_SNI tuy chinh"
    read -r -p " Chon [1-4/tuy chinh] [$default_choice]: " choice
    choice="${choice:-$default_choice}"
    case "$choice" in
        1) FAKE_SNI="api24-normal-alisg.tiktokv.com#FreeTiktok" ;;
        2) FAKE_SNI="172.67.168.158#FreeVNPT" ;;
        3) FAKE_SNI="$NEW_FAKE_SNI" ;;
        4) FAKE_SNI="$DEF_FAKE_SNI" ;;
        "tuy chinh") ;;
        *) FAKE_SNI="$choice" ;;
    esac
    ok "FAKE_SNI: $FAKE_SNI"
}
ask_transport(){
    local choice mode_choice default_choice="3"
    case "$TRANSPORT" in
        xhttp) default_choice="2" ;;
        websocket) default_choice="1" ;;
    esac
    echo -e " ${BLUE}[i]${NC}  Chon transport:"
    echo "   1. WebSocket (on dinh / ho tro client rong nhat)"
    echo "   2. xHTTP (transport HTTP hien dai)"
    echo "   3. Ca WebSocket + xHTTP"
    read -r -p " Chon [1/2/3] [$default_choice]: " choice
    choice="${choice:-$default_choice}"
    case "$choice" in
        1) TRANSPORT="websocket" ;;
        2) TRANSPORT="xhttp" ;;
        3) TRANSPORT="websocket,xhttp" ;;
        *) warn "Lua chon khong hop le; giu lai $TRANSPORT." ;;
    esac
    if [[ "$TRANSPORT" == *xhttp* ]]; then
        echo "   xHTTP mode:"
        echo "   1. packet-up"
        echo "   2. stream-up"
        echo "   3. stream-one"
        echo "   4. auto (mac dinh moi)"
        case "$XHTTP_MODE" in packet-up) mode_choice=1 ;; stream-up) mode_choice=2 ;; stream-one) mode_choice=3 ;; *) mode_choice=4 ;; esac
        read -r -p " Chon xHTTP mode [1/2/3/4] [$mode_choice]: " choice
        choice="${choice:-$mode_choice}"
        case "$choice" in 1) XHTTP_MODE="packet-up" ;; 2) XHTTP_MODE="stream-up" ;; 3) XHTTP_MODE="stream-one" ;; 4) XHTTP_MODE="auto" ;; *) warn "Mode khong hop le; giu lai $XHTTP_MODE." ;; esac
    fi
    if [[ "$TRANSPORT" == *xhttp* ]]; then
        ok "Transport: $TRANSPORT (xHTTP mode: $XHTTP_MODE)"
    else
        ok "Transport: $TRANSPORT"
    fi
}
quick_tunnel_transport(){
    TRANSPORT="websocket"
    warn "Luu y: Quick Tunnel (trycloudflare.com) khong ho tro xHTTP."
    ok "Transport: WebSocket"
}

ask_port_mode(){
    local choice default_choice="2"
    echo -e " ${BLUE}[i]${NC}  Chon port cho link VLESS:"
    echo "   1. Chi port 80 (KHONG TLS)"
    echo "   2. Chi port 443 (TLS, mac dinh)"
    echo "   3. Ca 80 + 443"
    read -r -p " Chon [1/2/3] [$default_choice]: " choice
    choice="${choice:-$default_choice}"
    case "$choice" in
        1) PORT_MODE="80" ;;
        2) PORT_MODE="443" ;;
        3) PORT_MODE="both" ;;
        *) warn "Lua chon khong hop le; giu lai ${PORT_MODE:-443}."; PORT_MODE="${PORT_MODE:-443}" ;;
    esac
    ok "Che do port: $PORT_MODE"
}
env_get(){ grep -E "^$1=" .env 2>/dev/null | head -n1 | cut -d= -f2-; }

run_as_root(){
    if [ "$(id -u)" = "0" ]; then "$@"; else sudo "$@"; fi
}

uuid_gen(){
    if command -v python3 >/dev/null 2>&1; then
        python3 -c 'import uuid; print(uuid.uuid4())'
    elif command -v uuidgen >/dev/null 2>&1; then
        uuidgen
    else
        cat /proc/sys/kernel/random/uuid 2>/dev/null
    fi
}

# ==================== Termux ====================
termux_bootstrap(){
    $IS_TERMUX || return 0
    echo
    echo -e " ${GREEN}========================================${NC}"
    echo -e " ${GREEN}  Ban dang chay server tren Termux!${NC}"
    echo -e " ${GREEN}========================================${NC}"
    echo
    if ! command -v python3 >/dev/null 2>&1; then
        info "Dang cai Python..."
        if ! pkg install -y python; then
            err "Cai Python that bai. Hay chay 'termux-change-repo', chon mirror hoat dong, sau do thu lai."
            return 1
        fi
    fi
    if ! python3 -m pip --version >/dev/null 2>&1; then
        err "Python pip chua san sang. Hay chay: pkg install python"
        return 1
    fi
    ok "Python Termux san sang."
}
# ==================== Python bootstrap ====================
detect_python(){
    if $IS_TERMUX; then
        if command -v python3 >/dev/null 2>&1; then echo python3; return; fi
        err "Khong tim thay Python 3. Hay chay: pkg install python"
        return
    fi
    if [ -x "$SCRIPT_DIR/.venv/bin/python" ]; then
        if "$SCRIPT_DIR/.venv/bin/python" -m pip --version >/dev/null 2>&1; then
            echo "$SCRIPT_DIR/.venv/bin/python"; return
        fi
        warn ".venv bi loi (khong co pip). Dang xoa..."
        rm -rf "$SCRIPT_DIR/.venv"
    fi
    if command -v python3 >/dev/null 2>&1; then echo python3; return; fi
    if command -v python >/dev/null 2>&1; then
        if python -c 'import sys; sys.exit(0 if sys.version_info[0] >= 3 else 1)' 2>/dev/null; then
            echo python; return
        fi
    fi
    err "Khong tim thay Python 3. Hay cai: sudo apt install python3 python3-venv python3-pip"
}

install_venv_package(){
    local py="$1"
    command -v apt-get >/dev/null 2>&1 || return 1
    local pyver
    pyver="$("$py" -c 'import sys; print(f"{sys.version_info.major}.{sys.version_info.minor}")' 2>/dev/null || echo "3")"
    info "Dang tu cai python${pyver}-venv python3-pip qua apt..."
    run_as_root apt-get update -qq 2>/dev/null
    run_as_root apt-get install -y -qq "python${pyver}-venv" python3-pip 2>&1 | tail -3
}

ensure_python_deps(){
    local py="$1"
    if "$py" -c "import dotenv, requests" 2>/dev/null; then return 0; fi
    warn "Thieu Python dependencies. Dang cai..."

    # Termux chay bang Python he thong, khong dung .venv, apt hay sudo.
    if $IS_TERMUX; then
        if "$py" -m pip install --user -q python-dotenv requests; then
            "$py" -c "import dotenv, requests" 2>/dev/null && { ok "Da cai dependencies can thiet."; return 0; }
        fi
        err "Cai dependencies can thiet that bai. Kiem tra ket noi mang roi thu lai."
        return 1
    fi
    # Neu dang o trong venv
    if "$py" -c 'import sys; sys.exit(0 if hasattr(sys, "real_prefix") or (hasattr(sys, "base_prefix") and sys.base_prefix != sys.prefix) else 1)' 2>/dev/null; then
        if "$py" -m pip install -q python-dotenv requests 2>&1 | tail -3; then
            "$py" -c "import dotenv, requests" 2>/dev/null && { ok "Deps installed."; return 0; }
        fi
        if [[ "$py" = "$SCRIPT_DIR/.venv/"* ]]; then
            warn ".venv bi loi. Dang tao lai..."
            rm -rf "$SCRIPT_DIR/.venv"
            py="$(command -v python3 2>/dev/null || command -v python 2>/dev/null)"
            [ -z "$py" ] && { err "Khong co Python3 he thong."; return 1; }
        else
            err "pip that bai trong venv ben ngoai."; return 1
        fi
    fi

    # pip --user
    if "$py" -m pip install --user -q python-dotenv requests 2>/dev/null; then
        "$py" -c "import dotenv, requests" 2>/dev/null && { ok "Da cai dependencies (--user)."; return 0; }
    fi
    # --break-system-packages
    if "$py" -m pip install --break-system-packages -q python-dotenv requests 2>/dev/null; then
        "$py" -c "import dotenv, requests" 2>/dev/null && { ok "Deps installed."; return 0; }
    fi

    # Tao .venv
    info "Dang tao .venv..."
    rm -rf "$SCRIPT_DIR/.venv"
    if ! "$py" -m venv "$SCRIPT_DIR/.venv" 2>/dev/null || [ ! -x "$SCRIPT_DIR/.venv/bin/python" ]; then
        install_venv_package "$py"
        rm -rf "$SCRIPT_DIR/.venv"
        "$py" -m venv "$SCRIPT_DIR/.venv" 2>/dev/null
    fi
    [ -x "$SCRIPT_DIR/.venv/bin/python" ] || { err "Tao .venv that bai."; return 1; }
    local venv_py="$SCRIPT_DIR/.venv/bin/python"
    "$venv_py" -m pip install -q python-dotenv requests 2>&1 | tail -3
    if "$venv_py" -c "import dotenv, requests" 2>/dev/null; then
        ok "Da cai dependencies vao .venv/."
        PYBIN="$venv_py"; return 0
    fi
    err "Cai dependencies that bai."; return 1
}

# google-auth chi can khi .env co FIREBASE_SERVICE_ACCOUNT (dung service account thay vi secret/token).
ensure_firebase_auth_dep(){
    local py="$1"
    [ -n "$(env_get FIREBASE_SERVICE_ACCOUNT)" ] || return 0
    "$py" -c "import google.auth" 2>/dev/null && return 0
    info "Dang cai google-auth cho Firebase service account..."
    "$py" -m pip install -q google-auth 2>/dev/null \
        || "$py" -m pip install --user -q google-auth 2>/dev/null \
        || "$py" -m pip install --break-system-packages -q google-auth 2>/dev/null
    "$py" -c "import google.auth" 2>/dev/null && ok "Da cai google-auth." \
        || warn "Khong cai duoc google-auth; Firebase se bo qua service account (hay dung FIREBASE_AUTH)."
}

prepare_python(){
    PYBIN="$(detect_python)"
    [ -z "$PYBIN" ] && return 1
    ensure_python_deps "$PYBIN" || return 1
    ensure_firebase_auth_dep "$PYBIN"
    # Keep a virtualenv interpreter path intact. Resolving its symlink points
    # at the base Python and drops packages installed in .venv.
    if [[ "$PYBIN" = /* ]]; then PYBIN_ABS="$PYBIN"
    else PYBIN_ABS="$(command -v "$PYBIN" 2>/dev/null)"; fi
    ok "Python san sang: $PYBIN_ABS"
}

# ==================== .env ====================
write_env(){
    UUID="${UUID:-$(uuid_gen)}"
    [ -n "$UUID" ] || { err "Khong tao duoc VLESS UUID."; return 1; }
    # Giu cac khoa GUARD_*/FIREBASE_* khac (FIREBASE_AUTH, FIREBASE_SERVICE_ACCOUNT, GUARD_BLOCK_UA...)
    # truoc khi ghi de .env; cac khoa duoc quan ly o duoi se ghi lai tu bien.
    local kept_extra
    kept_extra="$(grep -E '^(FIREBASE_|GUARD_)' .env 2>/dev/null | grep -vE '^(FIREBASE_DB_URL|FIREBASE_PATH|GUARD_ENABLED|GUARD_MODE|GUARD_ACTION)=' || true)"
    {
        echo "RUN_MODE=$RUN_MODE"; echo "PORT=$PORT"; echo "XRAY_UUID=$UUID"
        echo "FAKE_SNI=$FAKE_SNI"; echo "WS_PATH=$WS_PATH"; echo "WS_HOST=$WS_HOST"
        echo "TRANSPORT=$TRANSPORT"; echo "XHTTP_MODE=$XHTTP_MODE"; echo "ENABLE_WARP=$ENABLE_WARP"
        echo "WEBHOOK_URL=$WEBHOOK_URL"; echo "TUNNEL_TOKEN=$TUNNEL_TOKEN"
        echo "COUNTRY_CODE=$COUNTRY_CODE"
        echo "CUSTOM_DOMAIN=$CUSTOM_DOMAIN"
        echo "PORT_MODE=$PORT_MODE"
        echo "DNSECH=$DNSECH"; echo "TLS_PORT=$TLS_PORT"; echo "TLS_KEY=$TLS_KEY"; echo "TLS_PEM=$TLS_PEM"
        echo "PASSWORD=$PASSWORD"; echo "LOGGER_HOST=$LOGGER_HOST"; echo "DEBUG_MODE=$DEBUG_MODE"; echo "FRP_INFO_FORMAT=$FRP_INFO_FORMAT"
        echo "GUARD_ENABLED=$GUARD_ENABLED"; echo "GUARD_MODE=$GUARD_MODE"; echo "GUARD_ACTION=$GUARD_ACTION"
        echo "FIREBASE_DB_URL=$FIREBASE_DB_URL"; echo "FIREBASE_PATH=$FIREBASE_PATH"
        [ -n "$kept_extra" ] && printf '%s\n' "$kept_extra"
    } > .env
    ok "Da ghi .env (RUN_MODE=$RUN_MODE)"
}

load_existing(){
    [ -f .env ] || return 0
    UUID="$(env_get XRAY_UUID)"; FAKE_SNI="$(env_get FAKE_SNI)"
    WS_PATH="$(env_get WS_PATH)"; WS_PATH="${WS_PATH:-$DEF_WS_PATH}"; WS_HOST="$(env_get WS_HOST)"
    TUNNEL_TOKEN="$(env_get TUNNEL_TOKEN)"; ENABLE_WARP="$(env_get ENABLE_WARP)"
    WEBHOOK_URL="$(env_get WEBHOOK_URL)"; TRANSPORT="$(env_get TRANSPORT)"; XHTTP_MODE="$(env_get XHTTP_MODE)"
    XHTTP_MODE="${XHTTP_MODE:-$DEF_XHTTP_MODE}"
    COUNTRY_CODE="$(env_get COUNTRY_CODE)"
    CUSTOM_DOMAIN="$(env_get CUSTOM_DOMAIN)"
    PORT_MODE="$(env_get PORT_MODE)"
    PORT_MODE="${PORT_MODE:-443}"
    ENABLE_WARP="${ENABLE_WARP:-false}"
    DNSECH="$(env_get DNSECH)"; TLS_PORT="$(env_get TLS_PORT)"; TLS_KEY="$(env_get TLS_KEY)"; TLS_PEM="$(env_get TLS_PEM)"
    PASSWORD="$(env_get PASSWORD)"; LOGGER_HOST="$(env_get LOGGER_HOST)"; LOGGER_HOST="${LOGGER_HOST:-127.0.0.1}"
    DEBUG_MODE="$(env_get DEBUG_MODE)"; DEBUG_MODE="${DEBUG_MODE:-false}"
    FRP_INFO_FORMAT="$(env_get FRP_INFO_FORMAT)"; FRP_INFO_FORMAT="${FRP_INFO_FORMAT:-plain}"
    GUARD_ENABLED="$(env_get GUARD_ENABLED)"; GUARD_ENABLED="${GUARD_ENABLED:-true}"
    GUARD_MODE="$(env_get GUARD_MODE)"; GUARD_MODE="${GUARD_MODE:-enforce}"
    GUARD_ACTION="$(env_get GUARD_ACTION)"; GUARD_ACTION="${GUARD_ACTION:-502}"
    FIREBASE_DB_URL="$(env_get FIREBASE_DB_URL)"
    FIREBASE_PATH="$(env_get FIREBASE_PATH)"; FIREBASE_PATH="${FIREBASE_PATH:-vless}"
}

advanced_settings(){
    [ -f .env ] || { err "Hay setup mot che do truoc."; return 1; }
    load_existing
    RUN_MODE="$(env_get RUN_MODE)"; PORT="$(env_get PORT)"
    header "Cau hinh nang cao"
    info "Enter de giu gia tri; nhap - de xoa mot gia tri tuy chon."
    local value
    value="$(ask_val 'WARP: false / true / ip6only' "$ENABLE_WARP")"
    case "$value" in false|true|ip6only) ENABLE_WARP="$value" ;; *) err "WARP khong hop le"; return 1 ;; esac
    DNSECH="$(ask_val 'ECH DoH URL (vd https://1.1.1.1/dns-query)' "$DNSECH")"; [ "$DNSECH" = "-" ] && DNSECH=""
    TLS_PORT="$(ask_val 'TLS listener (vd 0.0.0.0:443 hoac [::]:443)' "$TLS_PORT")"; [ "$TLS_PORT" = "-" ] && TLS_PORT=""
    if [ -n "$TLS_PORT" ]; then
        TLS_PEM="$(ask_val 'TLS certificate PEM path' "$TLS_PEM")"
        TLS_KEY="$(ask_val 'TLS private key path' "$TLS_KEY")"
        warn "TLS listener chi phuc vu transport dau tien. Can cert/key co san; khong tu tao cert."
    fi
    LOGGER_HOST="$(ask_val 'Logger listen IP (nen giu localhost)' "$LOGGER_HOST")"
    read -r -s -p " Logger password (Enter giu cu, - de xoa): " value; echo
    if [ "$value" = "-" ]; then PASSWORD=""; elif [ -n "$value" ]; then PASSWORD="$value"; fi
    value="$(ask_val 'Debug logs: false / true' "$DEBUG_MODE")"
    case "$value" in false|true) DEBUG_MODE="$value" ;; *) err "Debug khong hop le"; return 1 ;; esac
    value="$(ask_val 'frp_info.config format: plain / base64' "$FRP_INFO_FORMAT")"
    case "$value" in plain|base64) FRP_INFO_FORMAT="$value" ;; *) err "Format khong hop le"; return 1 ;; esac
    local guard_now="enforce"
    [ "$GUARD_ENABLED" = "false" ] && guard_now="off" || guard_now="$GUARD_MODE"
    value="$(ask_val 'Guard chan trinh duyet/tool la: enforce / monitor (chi ghi log) / off' "$guard_now")"
    case "$value" in
        enforce|monitor) GUARD_ENABLED="true"; GUARD_MODE="$value" ;;
        off) GUARD_ENABLED="false" ;;
        *) err "Guard khong hop le"; return 1 ;;
    esac
    value="$(ask_val 'Guard tra ve gi khi chan: 502 / close (dong im lang)' "$GUARD_ACTION")"
    case "$value" in 502|close) GUARD_ACTION="$value" ;; *) err "Guard action khong hop le"; return 1 ;; esac
    FIREBASE_DB_URL="$(ask_val 'Firebase Realtime DB URL (https://...firebasedatabase.app, - de tat)' "$FIREBASE_DB_URL")"; [ "$FIREBASE_DB_URL" = "-" ] && FIREBASE_DB_URL=""
    if [ -n "$FIREBASE_DB_URL" ]; then
        FIREBASE_PATH="$(ask_val 'Firebase path (nen la vless de khop Cloudflare Worker)' "$FIREBASE_PATH")"
        info "Xac thuc Firebase: them FIREBASE_SERVICE_ACCOUNT=./file.json hoac FIREBASE_AUTH=... vao .env"
    fi
    write_env || return 1
    info "Da luu. Khoi dong lai server de ap dung."
}

show_links(){
    local py
    py="$(detect_python)" || return 1
    "$py" "$SCRIPT_DIR/runtime_config.py" --show-links "$SCRIPT_DIR/frp_info.config"
}

# ==================== Chay nen (khong systemd) ====================
# Khoi chay nen: mot "launcher" bash giu main.py song (tu chay lai neu chet, giong Restart=always),
# ghi PID vao file. Khi dung: gui SIGTERM cho launcher -> chuyen cho main.py -> main.py tu dung
# xray/cloudflared roi thoat (can main.py co xu ly SIGTERM, ban kem theo da co).
is_running(){
    local pid
    [ -f "$PID_FILE" ] || return 1
    pid="$(cat "$PID_FILE" 2>/dev/null)"
    [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null || return 1
    # Tranh nham PID bi tai su dung: neu doc duoc /proc thi cmdline phai chua main.py
    if [ -r "/proc/$pid/cmdline" ]; then
        tr '\0' ' ' < "/proc/$pid/cmdline" 2>/dev/null | grep -q "main.py" || return 1
    fi
    return 0
}

stop_background(){
    local pid child i
    if ! is_running; then rm -f "$PID_FILE" "$CHILD_FILE"; return 1; fi
    pid="$(cat "$PID_FILE")"; child="$(cat "$CHILD_FILE" 2>/dev/null)"
    kill -TERM "$pid" 2>/dev/null
    for i in $(seq 1 20); do
        kill -0 "$pid" 2>/dev/null || break
        sleep 1
    done
    if kill -0 "$pid" 2>/dev/null; then
        warn "Server khong dung sau 20 giay, dang buoc dung (kill -9)..."
        [ -n "$child" ] && kill -KILL "$child" 2>/dev/null
        kill -KILL "$pid" 2>/dev/null
        warn "Neu xray/cloudflared con sot lai, dung: pkill -f './xray run'; pkill cloudflared"
    fi
    rm -f "$PID_FILE" "$CHILD_FILE"
    return 0
}

start_background(){
    [ -f .env ] || { err "Khong tim thay .env."; return 1; }
    prepare_python || return 1
    if is_running; then
        info "Dang dung ban dang chay (PID $(cat "$PID_FILE"))..."
        stop_background
    fi
    # Giu log gon: qua 5 MB thi cat bot ban cu
    if [ -f "$LOG_FILE" ] && [ "$(wc -c < "$LOG_FILE" 2>/dev/null || echo 0)" -gt 5242880 ]; then
        mv -f "$LOG_FILE" "$LOG_FILE.old"
    fi
    info "Dang khoi dong server chay nen..."
    nohup bash -c '
        cd "$1" || exit 1
        echo $$ > "$4"
        stop=0; child=""
        trap '"'"'stop=1; [ -n "$child" ] && kill -TERM "$child" 2>/dev/null'"'"' TERM INT
        while [ "$stop" = 0 ]; do
            PYTHONUNBUFFERED=1 "$2" "$3" &
            child=$!
            echo "$child" > "$5"
            wait "$child"; code=$?
            if [ "$stop" = 1 ]; then wait "$child" 2>/dev/null; break; fi
            echo "[run1] main.py thoat (ma $code), chay lai sau 10 giay..."
            sleep 10 & wait $!
        done
    ' run1-launcher "$SCRIPT_DIR" "$PYBIN_ABS" "$SCRIPT_DIR/main.py" "$PID_FILE" "$CHILD_FILE" \
        >> "$LOG_FILE" 2>&1 < /dev/null &
    disown 2>/dev/null || true
    sleep 2
    if is_running; then
        ok "Server dang chay nen (PID $(cat "$PID_FILE")). Log: $LOG_FILE"
        ok "Dang doi link VLESS..."
    else
        err "Khong khoi dong duoc. Xem log: tail -n 30 $LOG_FILE"
        return 1
    fi
}

wait_and_show_links(){
    # Doi main.py ghi frp_info.config
    local tries=0
    while [ $tries -lt 90 ]; do
        if [ -f "$SCRIPT_DIR/frp_info.config" ] && [ -s "$SCRIPT_DIR/frp_info.config" ]; then
            sleep 2  # cho main.py ghi xong
            echo
            header "Link VLESS"
            echo
            show_links
            echo
            ok "Sao chep mot link ben tren vao v2rayNG / Shadowrocket."
            if [ "$RUN_MODE" = "quick_tunnel" ]; then
                warn "Hostname Quick Tunnel thay doi sau moi lan khoi dong lai."
                info "Xem link moi sau khi khoi dong lai: cat $SCRIPT_DIR/frp_info.config"
            fi
            return 0
        fi
        sleep 1
        tries=$((tries + 1))
    done
    err "Het thoi gian doi link VLESS sau 90 giay."
    info "Kiem tra log: tail -n 30 $LOG_FILE"
    return 1
}

# ==================== Khoi dong server ====================
start_server(){
    rm -f "$SCRIPT_DIR/frp_info.config"
    if $IS_TERMUX; then
        prepare_python || return 1
        if [ "$RUN_MODE" != "direct" ] && ! command -v cloudflared >/dev/null 2>&1; then
            info "Quick/Named Tunnel can cloudflared. Dang cai package can thiet..."
            if ! pkg install -y cloudflared; then
                err "Cai cloudflared that bai. Hay kiem tra mirror/mang roi thu lai."
                return 1
            fi
        fi
        echo
        info "Dang chay server truc tiep (che do Termux)..."
        info "Nhan Ctrl+C de dung server."
        echo
        "$PYBIN_ABS" "$SCRIPT_DIR/main.py"
    else
        start_background || return 1
        wait_and_show_links
    fi
}

# ==================== Cac che do cai dat ====================
quick_mode(){
    header "Quick Tunnel"
    info "Khong can domain. Cloudflare cap hostname ngau nhien sau moi lan chay."
    load_existing

    setup_step "1/4" "Fake SNI"
    ask_fake_sni

    setup_step "2/4" "Port link VLESS"
    WS_PATH="${WS_PATH:-$DEF_WS_PATH}"
    quick_tunnel_transport
    RUN_MODE="quick_tunnel"; PORT="$DEF_PORT_QUICK"
    [ -n "$WS_HOST" ] && [ "$WS_HOST" != "$DEF_WS_HOST" ] && CUSTOM_DOMAIN="$WS_HOST"
    WS_HOST="$DEF_WS_HOST"
    ask_port_mode

    setup_step "3/4" "Vi tri node"
    ask_country

    setup_step "4/4" "Luu va khoi dong"
    write_env || return 1
    start_server
}

named_mode(){
    header "Named Cloudflare Tunnel"
    info "Can Cloudflare Zero Trust."
    echo -e " ${CYAN}Truoc khi tiep tuc trong Zero Trust:${NC}"
    echo "   - Networks -> Tunnels -> Create -> Cloudflared -> sao chep token."
    echo -e "   - Public Hostname -> Service = ${GREEN}http://127.0.0.1:8888${NC}"
    echo
    read -r -p " Nhan Enter khi san sang..." _
    load_existing
    [ "$(env_get RUN_MODE)" = "quick_tunnel" ] && TRANSPORT="$DEF_TRANSPORT"

    setup_step "1/6" "Domain va tunnel credentials"
    local def_host="${WS_HOST:-}"
    [ "$def_host" = "trycloudflare.com" ] || [ -z "$def_host" ] && def_host="${CUSTOM_DOMAIN:-}"
    WS_HOST="$(ask_val "Domain (vi du: vless.example.com)" "$def_host")"
    TUNNEL_TOKEN="$(ask_val "Tunnel connector token" "${TUNNEL_TOKEN:-}")"
    [ -z "$WS_HOST" ] || [ "$WS_HOST" = "trycloudflare.com" ] && { err "Can domain."; return 1; }
    [ -z "$TUNNEL_TOKEN" ] && { err "Can token."; return 1; }
    RUN_MODE="named_tunnel"; PORT="$DEF_PORT_NAMED"

    setup_step "2/6" "Fake SNI"
    ask_fake_sni

    setup_step "3/6" "Diem cuoi transport"
    WS_PATH="${WS_PATH:-$DEF_WS_PATH}"; TRANSPORT="${TRANSPORT:-$DEF_TRANSPORT}"
    ask_transport

    setup_step "4/6" "Port link VLESS"
    ask_port_mode

    setup_step "5/6" "Vi tri node"
    ask_country

    setup_step "6/6" "Luu va khoi dong"
    CUSTOM_DOMAIN="$WS_HOST"
    write_env || return 1
    start_server
}

direct_mode(){
    header "Direct Cloudflare"
    info "Khong dung cloudflared. Cloudflare chuyen tiep vao port 80."
    echo -e " ${CYAN}Truoc khi tiep tuc trong Cloudflare:${NC}"
    echo -e "   - ${GREEN}vless.example.com -> A -> <VPS IP>${NC}, proxy ${GREEN}ON${NC} (orange cloud)"
    echo -e "   - SSL/TLS -> ${GREEN}Flexible${NC}"
    echo -e "   - Cho phep TCP inbound ${GREEN}80${NC} tu IP Cloudflare"
    echo
    read -r -p " Nhan Enter khi san sang..." _
    load_existing
    [ "$(env_get RUN_MODE)" = "quick_tunnel" ] && TRANSPORT="$DEF_TRANSPORT"

    setup_step "1/6" "Domain va origin listener"
    local def_host="${WS_HOST:-}"
    [ "$def_host" = "trycloudflare.com" ] || [ -z "$def_host" ] && def_host="${CUSTOM_DOMAIN:-}"
    WS_HOST="$(ask_val "Domain" "$def_host")"
    PORT="$(ask_val "Origin listen address:port" "$DEF_PORT_DIRECT")"
    [ -z "$WS_HOST" ] || [ "$WS_HOST" = "trycloudflare.com" ] && { err "Can domain."; return 1; }
    RUN_MODE="direct"

    setup_step "2/6" "Fake SNI"
    ask_fake_sni

    setup_step "3/6" "Diem cuoi transport"
    WS_PATH="${WS_PATH:-$DEF_WS_PATH}"; TRANSPORT="${TRANSPORT:-$DEF_TRANSPORT}"
    ask_transport

    setup_step "4/6" "Port link VLESS"
    ask_port_mode

    setup_step "5/6" "Vi tri node"
    ask_country

    setup_step "6/6" "Luu va khoi dong"
    CUSTOM_DOMAIN="$WS_HOST"
    write_env || return 1
    start_server
}
# ==================== Quan ly server (chay nen) ====================
service_manager(){
    while true; do
        header "Quan ly server (chay nen, khong systemd)"
        local st
        if is_running; then
            st="${GREEN}● Dang chay${NC} (PID $(cat "$PID_FILE"))"
        else
            st="${RED}● Da dung${NC}"
        fi
        echo -e "  Server  : $st"
        [ -f .env ] && echo -e "  Mode    : ${CYAN}$(env_get RUN_MODE)${NC}  →  $(env_get WS_HOST)"
        echo -e "  Log     : $LOG_FILE"
        echo
        echo " 1. Khoi dong (chay nen)"
        echo " 2. Dung"
        echo " 3. Khoi dong lai"
        echo " 4. Xem log (truc tiep)"
        echo " 5. Trang thai"
        echo " 6. Xem link VLESS"
        echo " 7. Chay truc tiep trong terminal nay (Ctrl+C de dung)"
        echo " 0. Quay lai"
        read -r -p " Chon [0-7]: " c
        case "$c" in
            1) start_background && wait_and_show_links ;;
            2) stop_background && ok "Da dung." || info "Khong dang chay." ;;
            3) start_background && wait_and_show_links ;;
            4) if [ -f "$LOG_FILE" ]; then info "Nhan Ctrl+C de dung xem log."; echo; tail -n 50 -f "$LOG_FILE"
               else info "Chua co log."; fi ;;
            5) if is_running; then ok "Dang chay, PID $(cat "$PID_FILE")"; echo; tail -n 15 "$LOG_FILE" 2>/dev/null
               else info "Server dang dung."; fi ;;
            6) if [ -f "$SCRIPT_DIR/frp_info.config" ] && [ -s "$SCRIPT_DIR/frp_info.config" ]; then
                   header "Link VLESS"; echo; show_links; echo
               else info "Chua co link. Hay khoi dong server truoc."; fi ;;
            7) if is_running; then warn "Dang co ban chay nen; dung no truoc de tranh trung cong."
               else prepare_python && { info "Nhan Ctrl+C de dung."; echo; "$PYBIN_ABS" "$SCRIPT_DIR/main.py"; }; fi ;;
            0) return ;;
            *) err "Lua chon khong hop le" ;;
        esac
        pause_next
    done
}

# ==================== Go cai dat ====================
uninstall_all(){
    header "Go cai dat"
    info "CHI xoa file do project nay tai ve/tao ra."
    echo -e " ${YELLOW}Se xoa:${NC}"
    echo "   Binaries: xray, cloudflared, wgcf-cli"
    echo "   Tao ra: .env, config.json, wgcf.json, frp_info.*, config.yml"
    echo "   Thu muc: xray_bin, wgcf_bin, __pycache__, .venv"
    is_running && echo -e "   Se dung server dang chay nen (PID $(cat "$PID_FILE"))"
    echo "   Log: xray-vless.log, .xray-vless.pid"
    echo
    info "KHONG BAO GIO xoa file source."
    echo
    ask_yes_no "Tiep tuc?" "n" || { info "Da huy."; return; }
    # Dung server chay nen neu dang chay
    if is_running; then stop_background && ok "Da dung server chay nen."; fi
    # File
    local removed=0
    for f in xray xray.exe cloudflared cloudflared.exe wgcf-cli wgcf-cli.exe \
             .env config.json wgcf.json wgcf.xray.json frp_info.json frp_info.config frp_info.base64 \
             frpc.toml config.yml xray.zip cloudflared_temp.archive wgcf-cli.tar.zstd \
             xray-vless.log xray-vless.log.old .xray-vless.pid .xray-vless.child; do
        [ -e "$f" ] && rm -rf -- "$f" && { ok "Removed $f"; removed=1; }
    done
    for d in xray_bin wgcf_bin __pycache__ .venv; do
        [ -d "$d" ] && rm -rf -- "$d" && { ok "Removed $d/"; removed=1; }
    done
    [ "$removed" = "0" ] && info "Da sach." || ok "Hoan tat."
}

# ==================== Menu chinh ====================
termux_bootstrap || { err "Khong the chuan bi Termux. Hay sua package/mirror roi chay lai."; exit 1; }
while true; do
    header "May chu Xray VLESS-WS"
    $IS_TERMUX && echo -e "  ${GREEN}[Termux]${NC} Che do truc tiep (khong systemd)"
    # Hien trang thai hien tai
    if is_running; then
        echo -e "  ${GREEN}● Server dang chay nen${NC} (PID $(cat "$PID_FILE"))  $(env_get RUN_MODE) → $(env_get WS_HOST)"
        echo
    fi
    echo " 1. [1] Quick Tunnel - [tao ngay khong can domain]"
    echo " 2. [2] Named Cloudflare Tunnel - [can domain]"
    echo " 3. [3] Direct Cloudflare - [can domain + public port]"
    echo " 4. Quan ly server (khoi dong / dung / xem log)"
    echo " 5. Go cai dat"
    echo " 6. Thoat"
    echo " 7. Cau hinh nang cao (WARP / ECH / TLS / logger / Base64 / Guard / Firebase)"
    read -r -p " Chon [1-7]: " MENU_CHOICE
    case "$MENU_CHOICE" in
        1) quick_mode ;;
        2) named_mode ;;
        3) direct_mode ;;
        4) service_manager ;;
        5) uninstall_all ;;
        6) exit 0 ;;
        7) advanced_settings ;;
        *) err "Lua chon khong hop le" ;;
    esac
    pause_next
done
