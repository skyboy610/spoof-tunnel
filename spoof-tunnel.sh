#!/bin/bash

# ============================================================
#  Spoof Tunnel - Automated Installer & Manager
#  Project: https://github.com/skyboy610/spoof-tunnel
#  Version: v1.0.2
# ============================================================

# No set -e: interactive script handles errors manually

# ──────────────── Colors ────────────────
RED='\033[1;31m'
GREEN='\033[1;32m'
YELLOW='\033[1;33m'
BLUE='\033[1;34m'
MAGENTA='\033[1;35m'
CYAN='\033[1;36m'
WHITE='\033[1;37m'
ORANGE='\033[38;5;208m'
PINK='\033[38;5;205m'
GRAY='\033[1;90m'
NC='\033[0m'

# ──────────────── Paths ────────────────
INSTALL_DIR="/opt/spoof-tunnel"
BIN_PATH="${INSTALL_DIR}/spoof"
CONFIG_PATH="${INSTALL_DIR}/config.json"
SERVICE_NAME="spoof-tunnel"
SERVICE_FILE="/etc/systemd/system/${SERVICE_NAME}.service"
VERSION="v1.0.2"
GITHUB_REPO="skyboy610/spoof-tunnel"
GITHUB_REPO_UPSTREAM="ParsaKSH/spoof-tunnel"
GITHUB_URL="https://github.com/${GITHUB_REPO}/releases/download/${VERSION}"
GITHUB_URL_UPSTREAM="https://github.com/${GITHUB_REPO_UPSTREAM}/releases/download/${VERSION}"

# ──────────────── Functions ────────────────

print_banner() {
    clear
    echo -e "${CYAN}"
    echo "╔══════════════════════════════════════════════════════════════╗"
    echo "║                                                            ║"
    echo -e "║       ${MAGENTA}███████╗██████╗  ██████╗  ██████╗ ███████╗${CYAN}          ║"
    echo -e "║       ${MAGENTA}██╔════╝██╔══██╗██╔═══██╗██╔═══██╗██╔════╝${CYAN}          ║"
    echo -e "║       ${MAGENTA}███████╗██████╔╝██║   ██║██║   ██║█████╗  ${CYAN}          ║"
    echo -e "║       ${MAGENTA}╚════██║██╔═══╝ ██║   ██║██║   ██║██╔══╝  ${CYAN}          ║"
    echo -e "║       ${MAGENTA}███████║██║     ╚██████╔╝╚██████╔╝██║     ${CYAN}          ║"
    echo -e "║       ${MAGENTA}╚══════╝╚═╝      ╚═════╝  ╚═════╝ ╚═╝     ${CYAN}          ║"
    echo "║                                                            ║"
    echo -e "║          ${WHITE}Spoof Tunnel Manager ${ORANGE}[${VERSION}]${CYAN}                    ║"
    echo -e "║          ${GRAY}IP Spoofing Bidirectional Tunnel${CYAN}                 ║"
    echo "║                                                            ║"
    echo "╚══════════════════════════════════════════════════════════════╝"
    echo -e "${NC}"
}

msg_info() {
    echo -e "${GREEN}[✓] $1${NC}"
}

msg_warn() {
    echo -e "${YELLOW}[!] $1${NC}"
}

msg_err() {
    echo -e "${RED}[✗] $1${NC}"
}

msg_ask() {
    echo -e "${CYAN}[?] $1${NC}"
}

line() {
    echo -e "${GRAY}────────────────────────────────────────────────────────${NC}"
}

check_root() {
    if [[ $EUID -ne 0 ]]; then
        msg_err "In script bayad ba root ejra shavad!"
        msg_err "Lotfan ba 'sudo bash spoof-tunnel.sh' ejra konid."
        exit 1
    fi
}

validate_ip() {
    local ip="$1"
    if [[ -z "$ip" ]]; then
        return 1
    fi
    # Check IPv4 format: x.x.x.x where x is 0-255
    local IFS='.'
    local -a octets=($ip)
    [[ ${#octets[@]} -ne 4 ]] && return 1
    for octet in "${octets[@]}"; do
        # Must be a number
        [[ ! "$octet" =~ ^[0-9]+$ ]] && return 1
        # Must be 0-255
        (( octet < 0 || octet > 255 )) && return 1
    done
    return 0
}

validate_port() {
    local port="$1"
    [[ "$port" =~ ^[0-9]+$ ]] && (( port >= 1 && port <= 65535 ))
}

ask_ip() {
    local prompt="$1"
    local varname="$2"
    local required="${3:-true}"
    local default="${4:-}"
    local result=""

    while true; do
        msg_ask "$prompt"
        read -rp "    > " result
        if [[ -z "$result" ]] && [[ -n "$default" ]]; then
            result="$default"
            msg_warn "Az ${default} estefade mishavad."
            break
        fi
        if [[ -z "$result" ]] && [[ "$required" == "true" ]]; then
            msg_err "Vared kardan in field zarori ast!"
            continue
        fi
        if [[ -n "$result" ]] && ! validate_ip "$result"; then
            msg_err "IP namotabar! Format dorost: x.x.x.x (masalan 1.2.3.4)"
            continue
        fi
        break
    done
    eval "$varname='$result'"
}

ask_port() {
    local prompt="$1"
    local varname="$2"
    local default="$3"
    local result=""

    while true; do
        msg_ask "$prompt [default: ${default}]:"
        read -rp "    > " result
        if [[ -z "$result" ]]; then
            result="$default"
            break
        fi
        if ! validate_port "$result"; then
            msg_err "Port namotabar! Bayad adad 1-65535 bashad."
            continue
        fi
        break
    done
    eval "$varname='$result'"
}

detect_arch() {
    local arch
    arch=$(uname -m)
    case "$arch" in
        x86_64)  echo "amd64" ;;
        aarch64) echo "arm64" ;;
        armv7l)  echo "arm" ;;
        *)
            msg_err "Architecture '$arch' poshtibani nemishavad!"
            exit 1
            ;;
    esac
}

is_installed() {
    [[ -f "$BIN_PATH" ]] && [[ -f "$CONFIG_PATH" ]]
}

get_current_role() {
    if [[ -f "$CONFIG_PATH" ]]; then
        grep -o '"mode"[[:space:]]*:[[:space:]]*"[^"]*"' "$CONFIG_PATH" 2>/dev/null | grep -o '"[^"]*"$' | tr -d '"'
    fi
}

# ──────────────── Spoof Test ────────────────

spoof_test_menu() {
    print_banner
    echo -e "${ORANGE}╔══════════════════════════════════════════╗${NC}"
    echo -e "${ORANGE}║       ${WHITE}Test Ersal Packet Spoof Shode${ORANGE}       ║${NC}"
    echo -e "${ORANGE}╚══════════════════════════════════════════╝${NC}"
    echo ""
    msg_warn "In test barresi mikonad ke aya server shoma mitavanad packet spoof shode ersal konad ya na."
    msg_warn "Bayad in test ra roye HAR DO server (Iran va Kharej) ejra konid."
    echo ""
    line

    echo -e "${CYAN}[?] IP serveri ke mikhahed packet be an beresad (target-ip):${NC}"
    read -rp "    > " TARGET_IP
    if [[ -z "$TARGET_IP" ]]; then
        msg_err "Target IP vared nashod!"
        read -rp "Enter bezanid..." _
        return
    fi
    if ! validate_ip "$TARGET_IP"; then
        msg_err "IP namotabar! Format dorost: x.x.x.x"
        read -rp "Enter bezanid..." _
        return
    fi

    echo -e "${CYAN}[?] IP fake ke mikhahed be jaye IP vagheie server shoma ersal shavad (spoof-ip):${NC}"
    read -rp "    > " SPOOF_IP
    if [[ -z "$SPOOF_IP" ]]; then
        msg_err "Spoof IP vared nashod!"
        read -rp "Enter bezanid..." _
        return
    fi
    if ! validate_ip "$SPOOF_IP"; then
        msg_err "IP namotabar! Format dorost: x.x.x.x"
        read -rp "Enter bezanid..." _
        return
    fi

    echo ""
    line
    msg_warn "Marahel test:"
    echo -e "${YELLOW}  1. ${WHITE}Yek rule iptables SNAT ezafe mishavad${NC}"
    echo -e "${YELLOW}  2. ${WHITE}5 packet ping be target-ip ersal mishavad${NC}"
    echo -e "${YELLOW}  3. ${WHITE}Rule iptables hazf mishavad${NC}"
    echo ""
    msg_warn "Dar server moghabel bayad in dastoor ra ejra konid:"
    echo -e "${GREEN}     sudo tcpdump icmp -i any${NC}"
    echo ""

    # Check iptables exists
    if ! command -v iptables &>/dev/null; then
        msg_err "iptables nasb nist! Aval nasb konid: apt install iptables"
        read -rp "Enter bezanid..." _
        return
    fi

    echo -e "${CYAN}[?] Aya amadeh hastid? (y/n):${NC}"
    read -rp "    > " CONFIRM
    if [[ "$CONFIRM" != "y" && "$CONFIRM" != "Y" ]]; then
        return
    fi

    echo ""
    msg_info "Dar hal ezafe kardan rule iptables..."

    # Trap to cleanup iptables rule if script is interrupted
    cleanup_iptables() {
        iptables -t nat -D POSTROUTING -d "$TARGET_IP" -j SNAT --to-source "$SPOOF_IP" 2>/dev/null || true
    }
    trap cleanup_iptables INT TERM

    iptables -t nat -A POSTROUTING -d "$TARGET_IP" -j SNAT --to-source "$SPOOF_IP" 2>/dev/null || {
        msg_err "Khata dar ezafe kardan rule iptables!"
        trap - INT TERM
        read -rp "Enter bezanid..." _
        return
    }

    msg_info "Dar hal ersal 5 packet ping be ${TARGET_IP} ba source IP ${SPOOF_IP}..."
    echo ""
    ping -c 5 -W 3 "$TARGET_IP" 2>&1 | while read -r pline; do
        echo -e "  ${GRAY}${pline}${NC}"
    done

    echo ""
    msg_info "Dar hal hazf kardan rule iptables..."
    cleanup_iptables
    trap - INT TERM

    echo ""
    line
    msg_info "Test tamam shod!"
    msg_warn "Agar dar server moghabel packet haye spoof shode ra didin = server shoma MITAVANAD packet spoof ersal konad."
    msg_err "Agar chizi nadidid = provider server shoma packet spoof shode ra DROP mikonad."
    echo ""
    read -rp "Enter bezanid..." _
}

# ──────────────── Install ────────────────

install_tunnel() {
    print_banner
    echo -e "${ORANGE}╔══════════════════════════════════════════╗${NC}"
    echo -e "${ORANGE}║         ${WHITE}Nasb Spoof Tunnel${ORANGE}                 ║${NC}"
    echo -e "${ORANGE}╚══════════════════════════════════════════╝${NC}"
    echo ""

    if is_installed; then
        local role
        role=$(get_current_role)
        msg_warn "Spoof Tunnel ghablan nasb shode ast! (Role: ${role})"
        echo -e "${CYAN}[?] Aya mikhahed hazf va az no nasb konid? (y/n):${NC}"
        read -rp "    > " CONFIRM
        if [[ "$CONFIRM" != "y" && "$CONFIRM" != "Y" ]]; then
            return
        fi
        uninstall_tunnel_silent
    fi

    # Select role
    echo -e "${MAGENTA}╔════════════════════════════════════╗${NC}"
    echo -e "${MAGENTA}║  ${WHITE}In script roye kodam server ast?${MAGENTA}  ║${NC}"
    echo -e "${MAGENTA}╠════════════════════════════════════╣${NC}"
    echo -e "${MAGENTA}║  ${CYAN}1) ${GREEN}Server Kharej (Server Mode)${MAGENTA}    ║${NC}"
    echo -e "${MAGENTA}║  ${CYAN}2) ${GREEN}Server Iran   (Client Mode)${MAGENTA}    ║${NC}"
    echo -e "${MAGENTA}╚════════════════════════════════════╝${NC}"
    echo ""
    read -rp "    Entekhab [1-2]: " ROLE_CHOICE

    case "$ROLE_CHOICE" in
        1) ROLE="server" ;;
        2) ROLE="client" ;;
        *)
            msg_err "Entekhab namotabar!"
            read -rp "Enter bezanid..." _
            return
            ;;
    esac

    echo ""
    line

    # Install dependencies
    msg_info "Dar hal nasb pishniazha (libpcap, iptables, wget, curl)..."
    if command -v apt-get &>/dev/null; then
        apt-get update -qq >/dev/null 2>&1
        apt-get install -y -qq libpcap-dev iptables wget curl file >/dev/null 2>&1
    elif command -v yum &>/dev/null; then
        yum install -y -q libpcap-devel iptables wget curl file >/dev/null 2>&1
    elif command -v dnf &>/dev/null; then
        dnf install -y -q libpcap-devel iptables wget curl file >/dev/null 2>&1
    fi

    # Verify at least one downloader exists
    if ! command -v wget &>/dev/null && ! command -v curl &>/dev/null; then
        msg_err "Na wget na curl nasb nist! Lotfan yeki ra nasb konid."
        read -rp "Enter bezanid..." _
        return
    fi
    msg_info "Pishniazha nasb shod."

    # Download binary
    local arch
    arch=$(detect_arch)
    msg_info "Dar hal sakhtan directory..."
    mkdir -p "$INSTALL_DIR"

    msg_info "Dar hal download binary (linux-${arch})..."

    # First try fork repo API, then upstream
    local RELEASE_JSON=""
    local API_URL="https://api.github.com/repos/${GITHUB_REPO}/releases/tags/${VERSION}"
    local API_URL_UPSTREAM="https://api.github.com/repos/${GITHUB_REPO_UPSTREAM}/releases/tags/${VERSION}"

    if command -v curl &>/dev/null; then
        RELEASE_JSON=$(curl -sL "$API_URL" 2>/dev/null)
        # If fork has no releases, try upstream
        if echo "$RELEASE_JSON" | grep -q "Not Found" 2>/dev/null || [[ -z "$RELEASE_JSON" ]]; then
            msg_warn "Release dar fork yaft nashod, talash az repo asli..."
            RELEASE_JSON=$(curl -sL "$API_URL_UPSTREAM" 2>/dev/null)
        fi
    elif command -v wget &>/dev/null; then
        RELEASE_JSON=$(wget -qO- "$API_URL" 2>/dev/null)
        if echo "$RELEASE_JSON" | grep -q "Not Found" 2>/dev/null || [[ -z "$RELEASE_JSON" ]]; then
            msg_warn "Release dar fork yaft nashod, talash az repo asli..."
            RELEASE_JSON=$(wget -qO- "$API_URL_UPSTREAM" 2>/dev/null)
        fi
    fi

    local DOWNLOAD_OK=false
    local ASSET_URL=""

    # Try to find the correct download URL from API response
    if [[ -n "$RELEASE_JSON" ]]; then
        # Match patterns like: spoof-linux-amd64, spoof-tunnel-linux-amd64, spoof_linux_amd64
        ASSET_URL=$(echo "$RELEASE_JSON" | grep -o '"browser_download_url"[^"]*"[^"]*linux[_-]'"${arch}"'[^"]*"' | head -1 | sed 's/.*"browser_download_url"[[:space:]]*:[[:space:]]*"//;s/"$//')
    fi

    if [[ -n "$ASSET_URL" ]]; then
        msg_info "Asset peida shod: $(basename "$ASSET_URL")"
        if command -v wget &>/dev/null; then
            wget -q --show-progress -O "$BIN_PATH" "$ASSET_URL" 2>&1 && [[ -s "$BIN_PATH" ]] && DOWNLOAD_OK=true
        elif command -v curl &>/dev/null; then
            curl -sL -o "$BIN_PATH" "$ASSET_URL" 2>&1 && [[ -s "$BIN_PATH" ]] && DOWNLOAD_OK=true
        fi
    fi

    # Fallback: try common naming patterns
    if [[ "$DOWNLOAD_OK" != "true" ]]; then
        msg_warn "Talash ba URL haye mamool..."
        local URLS=(
            "${GITHUB_URL}/spoof-linux-${arch}"
            "${GITHUB_URL}/spoof-tunnel-linux-${arch}"
            "${GITHUB_URL_UPSTREAM}/spoof-linux-${arch}"
            "${GITHUB_URL_UPSTREAM}/spoof-tunnel-linux-${arch}"
            "${GITHUB_URL_UPSTREAM}/spoof_linux_${arch}"
            "${GITHUB_URL_UPSTREAM}/spoof-tunnel_linux_${arch}"
        )
        for url in "${URLS[@]}"; do
            if command -v wget &>/dev/null; then
                wget -q --show-progress -O "$BIN_PATH" "$url" 2>&1
            elif command -v curl &>/dev/null; then
                curl -sL -o "$BIN_PATH" "$url" 2>&1
            fi
            if [[ -s "$BIN_PATH" ]]; then
                # Verify it's not an HTML error page
                local is_binary=true
                if command -v file &>/dev/null; then
                    file "$BIN_PATH" 2>/dev/null | grep -qiE "html|text|ascii" && is_binary=false
                else
                    head -c 4 "$BIN_PATH" 2>/dev/null | grep -q "ELF" || is_binary=false
                fi
                if [[ "$is_binary" == "true" ]]; then
                    DOWNLOAD_OK=true
                    break
                fi
            fi
        done
    fi

    if [[ "$DOWNLOAD_OK" != "true" ]]; then
        msg_err "Download binary movafagh nabod!"
        msg_warn "Mitavanid binary ra dasti az GitHub download konid:"
        echo -e "  ${CYAN}https://github.com/ParsaKSH/spoof-tunnel/releases/tag/${VERSION}${NC}"
        msg_warn "Va dar masir ${BIN_PATH} gharar dahid."
        echo ""
        msg_ask "Aya ghablan binary ra dasti download kardid va dar ${BIN_PATH} gharar dadid? (y/n):"
        read -rp "    > " MANUAL_OK
        if [[ "$MANUAL_OK" != "y" && "$MANUAL_OK" != "Y" ]]; then
            rm -f "$BIN_PATH"
            read -rp "Enter bezanid..." _
            return
        fi
        if [[ ! -s "$BIN_PATH" ]]; then
            msg_err "File dar ${BIN_PATH} yaft nashod ya khali ast!"
            read -rp "Enter bezanid..." _
            return
        fi
    fi

    chmod +x "$BIN_PATH"

    # Verify binary is a real executable, not an HTML error page
    if command -v file &>/dev/null; then
        if file "$BIN_PATH" 2>/dev/null | grep -qiE "html|text|ascii"; then
            msg_err "File download shode yek binary motabar nist! (Ehtemalon HTML error page)"
            msg_warn "Lotfan binary ra dasti az link zir download konid:"
            echo -e "  ${CYAN}https://github.com/ParsaKSH/spoof-tunnel/releases/tag/${VERSION}${NC}"
            rm -f "$BIN_PATH"
            read -rp "Enter bezanid..." _
            return
        fi
    else
        # Fallback: check if first bytes look like ELF binary
        if ! head -c 4 "$BIN_PATH" 2>/dev/null | grep -q "ELF"; then
            msg_err "File download shode yek binary motabar nist!"
            msg_warn "Lotfan binary ra dasti az link zir download konid:"
            echo -e "  ${CYAN}https://github.com/ParsaKSH/spoof-tunnel/releases/tag/${VERSION}${NC}"
            rm -f "$BIN_PATH"
            read -rp "Enter bezanid..." _
            return
        fi
    fi

    msg_info "Binary ba movafaghiat download shod."

    echo ""
    line

    # Transport type
    echo -e "${MAGENTA}╔════════════════════════════════════╗${NC}"
    echo -e "${MAGENTA}║   ${WHITE}Noe Protocol Tunnel:${MAGENTA}             ║${NC}"
    echo -e "${MAGENTA}╠════════════════════════════════════╣${NC}"
    echo -e "${MAGENTA}║   ${CYAN}1) ${GREEN}UDP${MAGENTA}                            ║${NC}"
    echo -e "${MAGENTA}║   ${CYAN}2) ${GREEN}ICMP (Echo)${MAGENTA}                    ║${NC}"
    echo -e "${MAGENTA}║   ${CYAN}3) ${GREEN}ICMP (Reply)${MAGENTA}                   ║${NC}"
    echo -e "${MAGENTA}╚════════════════════════════════════╝${NC}"
    read -rp "    Entekhab [1-3]: " TRANSPORT_CHOICE

    local TRANSPORT_TYPE="udp"
    local ICMP_MODE="echo"
    case "$TRANSPORT_CHOICE" in
        1) TRANSPORT_TYPE="udp"; ICMP_MODE="echo" ;;
        2) TRANSPORT_TYPE="icmp"; ICMP_MODE="echo" ;;
        3) TRANSPORT_TYPE="icmp"; ICMP_MODE="reply" ;;
        *)
            msg_err "Entekhab namotabar! Az UDP estefade mishavad."
            TRANSPORT_TYPE="udp"; ICMP_MODE="echo"
            ;;
    esac

    echo ""
    line

    # Generate keys
    msg_info "Dar hal tolid kelid haye ramznegari..."
    local KEY_OUTPUT
    KEY_OUTPUT=$("$BIN_PATH" generate-keys 2>&1) || {
        msg_err "Khata dar tolid kelid!"
        echo "$KEY_OUTPUT"
        read -rp "Enter bezanid..." _
        return
    }

    local PRIVATE_KEY PUBLIC_KEY
    PRIVATE_KEY=$(echo "$KEY_OUTPUT" | grep -i "private" | sed 's/.*:[[:space:]]*//' | tr -d '[:space:]' | head -1)
    PUBLIC_KEY=$(echo "$KEY_OUTPUT" | grep -i "public" | sed 's/.*:[[:space:]]*//' | tr -d '[:space:]' | head -1)

    if [[ -z "$PRIVATE_KEY" ]] || [[ -z "$PUBLIC_KEY" ]]; then
        msg_err "Kelid ha dorost extract nashodand!"
        msg_warn "Output:"
        echo "$KEY_OUTPUT"
        echo ""
        msg_ask "Private Key ra dasti vared konid:"
        read -rp "    > " PRIVATE_KEY
        msg_ask "Public Key ra dasti vared konid:"
        read -rp "    > " PUBLIC_KEY
    fi

    echo ""
    echo -e "${GREEN}╔══════════════════════════════════════════════════════════════╗${NC}"
    echo -e "${GREEN}║  ${WHITE}Kelid haye in server:${GREEN}                                      ║${NC}"
    echo -e "${GREEN}╠══════════════════════════════════════════════════════════════╣${NC}"
    echo -e "${GREEN}║  ${YELLOW}Private Key: ${CYAN}${PRIVATE_KEY}${NC}"
    echo -e "${GREEN}║  ${YELLOW}Public Key:  ${CYAN}${PUBLIC_KEY}${NC}"
    echo -e "${GREEN}╚══════════════════════════════════════════════════════════════╝${NC}"
    echo ""
    echo -e "${RED}╔══════════════════════════════════════════════════════════════╗${NC}"
    echo -e "${RED}║  ${WHITE}IN PUBLIC KEY RA COPY KONID!${RED}                                 ║${NC}"
    echo -e "${RED}║  ${WHITE}Bayad dar server MOGHABEL -> peer_public_key gharar begire${RED}   ║${NC}"
    echo -e "${RED}║  ${WHITE}Agar hanuz server moghabel nasb nashode, aval PUBLIC KEY${RED}     ║${NC}"
    echo -e "${RED}║  ${WHITE}har do server ra yaddash konid, bad nasb konid.${RED}              ║${NC}"
    echo -e "${RED}╚══════════════════════════════════════════════════════════════╝${NC}"
    echo ""
    msg_ask "Aya PUBLIC KEY server moghabel ra darid? (y/n):"
    read -rp "    > " HAS_PEER_KEY
    if [[ "$HAS_PEER_KEY" != "y" && "$HAS_PEER_KEY" != "Y" ]]; then
        msg_warn "Aval in script ra roye server moghabel ham ejra konid va PUBLIC KEY an ra yaddash konid."
        msg_warn "Bad dobare in script ra ejra konid va gozine 2 (Nasb) ra bezanid."
        echo ""
        read -rp "Enter bezanid..." _
        return
    fi
    line

    # Collect inputs based on role
    if [[ "$ROLE" == "server" ]]; then
        configure_server "$TRANSPORT_TYPE" "$ICMP_MODE" "$PRIVATE_KEY" "$PUBLIC_KEY"
    else
        configure_client "$TRANSPORT_TYPE" "$ICMP_MODE" "$PRIVATE_KEY" "$PUBLIC_KEY"
    fi
}

configure_server() {
    local TRANSPORT_TYPE="$1"
    local ICMP_MODE="$2"
    local PRIVATE_KEY="$3"
    local PUBLIC_KEY="$4"

    echo ""
    echo -e "${ORANGE}── Tanzimate Server Kharej ──${NC}"
    echo ""

    echo -e "${YELLOW}╔═══════════════════════════════════════════════════════════╗${NC}"
    echo -e "${YELLOW}║  ${WHITE}MOHEMM: Spoof IP ha bayad MOTEGHAABEL tanzim beshand:${YELLOW}    ║${NC}"
    echo -e "${YELLOW}║  ${CYAN}Server source_ip = Client peer_spoof_ip${YELLOW}                  ║${NC}"
    echo -e "${YELLOW}║  ${CYAN}Client source_ip = Server peer_spoof_ip${YELLOW}                  ║${NC}"
    echo -e "${YELLOW}╚═══════════════════════════════════════════════════════════╝${NC}"
    echo ""

    # Listen address
    local LISTEN_ADDR
    ask_ip "Kharej IP (IP in server ke tunnel roye an goosh midahad)" LISTEN_ADDR false "0.0.0.0"

    # Listen port (UDP only)
    local LISTEN_PORT=8080
    if [[ "$TRANSPORT_TYPE" == "udp" ]]; then
        ask_port "Kharej Port (Port ke tunnel roye an goosh midahad)" LISTEN_PORT "8080"
    fi

    # Spoof source IP
    local SPOOF_SRC
    ask_ip "Spoof Source IP (IP fake ke IN SERVER ba an packet ersal mikonad - haman ke dar Iran bayad peer_spoof_ip bezanid)" SPOOF_SRC true

    # Peer spoof IP
    local PEER_SPOOF
    ask_ip "Peer Spoof IP (IP fake ke IRAN ba an packet ersal mikonad - haman ke dar Iran source_ip mizanid)" PEER_SPOOF true

    # Client real IP
    local CLIENT_REAL_IP
    ask_ip "Iran IP (IP VAGHEIE server Iran ke javab be an ersal mishavad)" CLIENT_REAL_IP true

    # Peer public key
    msg_ask "Peer Public Key (Public Key serveri ke az server Iran gereftid):"
    read -rp "    > " PEER_PUB_KEY
    while [[ -z "$PEER_PUB_KEY" ]]; do
        msg_err "Peer Public Key zarori ast!"
        msg_ask "Peer Public Key:"
        read -rp "    > " PEER_PUB_KEY
    done

    # FEC
    echo ""
    msg_ask "FEC (Forward Error Correction) faal bashad? (y/n) [default: y]:"
    read -rp "    > " FEC_CHOICE
    local FEC_ENABLED="true"
    if [[ "$FEC_CHOICE" == "n" || "$FEC_CHOICE" == "N" ]]; then
        FEC_ENABLED="false"
    fi

    # Write config
    cat > "$CONFIG_PATH" <<EOFCONFIG
{
    "mode": "server",
    "transport": {
        "type": "${TRANSPORT_TYPE}",
        "icmp_mode": "${ICMP_MODE}",
        "protocol_number": 0
    },
    "listen": {
        "address": "${LISTEN_ADDR}",
        "port": ${LISTEN_PORT}
    },
    "spoof": {
        "source_ip": "${SPOOF_SRC}",
        "source_ipv6": "",
        "peer_spoof_ip": "${PEER_SPOOF}",
        "peer_spoof_ipv6": "",
        "client_real_ip": "${CLIENT_REAL_IP}",
        "client_real_ipv6": ""
    },
    "crypto": {
        "private_key": "${PRIVATE_KEY}",
        "peer_public_key": "${PEER_PUB_KEY}"
    },
    "performance": {
        "buffer_size": 131072,
        "mtu": 1400,
        "session_timeout": 600,
        "workers": 16,
        "read_buffer": 16777216,
        "write_buffer": 16777216
    },
    "reliability": {
        "enabled": true,
        "window_size": 128,
        "retransmit_timeout_ms": 300,
        "max_retries": 5,
        "ack_interval_ms": 50
    },
    "fec": {
        "enabled": ${FEC_ENABLED},
        "data_shards": 10,
        "parity_shards": 3
    },
    "keepalive": {
        "enabled": true,
        "interval_seconds": 30,
        "timeout_seconds": 120
    },
    "logging": {
        "level": "info",
        "file": ""
    }
}
EOFCONFIG

    msg_info "Config file sakhte shod: ${CONFIG_PATH}"
    create_systemd_service
    msg_info "Nasb ba movafaghiat anjam shod!"
    echo ""
    msg_warn "Baraye shoru tunnel: az menu 'Modiriat Tunnel' estefade konid."
    echo ""
    read -rp "Enter bezanid..." _
}

configure_client() {
    local TRANSPORT_TYPE="$1"
    local ICMP_MODE="$2"
    local PRIVATE_KEY="$3"
    local PUBLIC_KEY="$4"

    echo ""
    echo -e "${ORANGE}── Tanzimate Server Iran (Client) ──${NC}"
    echo ""

    echo -e "${YELLOW}╔═══════════════════════════════════════════════════════════╗${NC}"
    echo -e "${YELLOW}║  ${WHITE}MOHEMM: Spoof IP ha bayad MOTEGHAABEL tanzim beshand:${YELLOW}    ║${NC}"
    echo -e "${YELLOW}║  ${CYAN}Client source_ip = Server peer_spoof_ip${YELLOW}                  ║${NC}"
    echo -e "${YELLOW}║  ${CYAN}Server source_ip = Client peer_spoof_ip${YELLOW}                  ║${NC}"
    echo -e "${YELLOW}╚═══════════════════════════════════════════════════════════╝${NC}"
    echo ""

    # Kharej IP
    local SERVER_ADDR
    ask_ip "Kharej IP (IP VAGHEIE server kharej ke tunnel be an vasl mishavad)" SERVER_ADDR true

    # Kharej port
    local SERVER_PORT=8080
    if [[ "$TRANSPORT_TYPE" == "udp" ]]; then
        ask_port "Kharej Port (Port server kharej)" SERVER_PORT "8080"
    fi

    # SOCKS5 listen
    local SOCKS_ADDR
    ask_ip "SOCKS5 Listen Address (baraye panel/xray estefade mishavad)" SOCKS_ADDR false "127.0.0.1"

    local SOCKS_PORT
    ask_port "SOCKS5 Listen Port" SOCKS_PORT "1080"

    # Spoof source IP
    local SPOOF_SRC
    ask_ip "Spoof Source IP (IP fake ke IN SERVER IRAN ba an packet ersal mikonad - haman ke dar Kharej bayad peer_spoof_ip bezanid)" SPOOF_SRC true

    # Peer spoof IP
    local PEER_SPOOF
    ask_ip "Peer Spoof IP (IP fake ke KHAREJ ba an packet ersal mikonad - haman ke dar Kharej source_ip zadid)" PEER_SPOOF true

    # Peer public key
    msg_ask "Peer Public Key (Public Key serveri ke az server Kharej gereftid):"
    read -rp "    > " PEER_PUB_KEY
    while [[ -z "$PEER_PUB_KEY" ]]; do
        msg_err "Peer Public Key zarori ast!"
        msg_ask "Peer Public Key:"
        read -rp "    > " PEER_PUB_KEY
    done

    # FEC
    echo ""
    msg_ask "FEC (Forward Error Correction) faal bashad? (y/n) [default: y]:"
    read -rp "    > " FEC_CHOICE
    local FEC_ENABLED="true"
    if [[ "$FEC_CHOICE" == "n" || "$FEC_CHOICE" == "N" ]]; then
        FEC_ENABLED="false"
    fi

    # Write config
    cat > "$CONFIG_PATH" <<EOFCONFIG
{
    "mode": "client",
    "transport": {
        "type": "${TRANSPORT_TYPE}",
        "icmp_mode": "${ICMP_MODE}",
        "protocol_number": 0
    },
    "listen": {
        "address": "${SOCKS_ADDR}",
        "port": ${SOCKS_PORT}
    },
    "server": {
        "address": "${SERVER_ADDR}",
        "port": ${SERVER_PORT}
    },
    "spoof": {
        "source_ip": "${SPOOF_SRC}",
        "peer_spoof_ip": "${PEER_SPOOF}"
    },
    "crypto": {
        "private_key": "${PRIVATE_KEY}",
        "peer_public_key": "${PEER_PUB_KEY}"
    },
    "performance": {
        "buffer_size": 65535,
        "mtu": 1400,
        "session_timeout": 90,
        "workers": 4,
        "read_buffer": 4194304,
        "write_buffer": 4194304
    },
    "reliability": {
        "enabled": true,
        "window_size": 128,
        "retransmit_timeout_ms": 300,
        "max_retries": 5,
        "ack_interval_ms": 50
    },
    "fec": {
        "enabled": ${FEC_ENABLED},
        "data_shards": 10,
        "parity_shards": 3
    },
    "keepalive": {
        "enabled": true,
        "interval_seconds": 30,
        "timeout_seconds": 120
    },
    "logging": {
        "level": "info",
        "file": ""
    }
}
EOFCONFIG

    msg_info "Config file sakhte shod: ${CONFIG_PATH}"
    create_systemd_service
    msg_info "Nasb ba movafaghiat anjam shod!"
    echo ""
    msg_warn "Baraye shoru tunnel: az menu 'Modiriat Tunnel' estefade konid."
    echo ""
    read -rp "Enter bezanid..." _
}

create_systemd_service() {
    local ROLE
    ROLE=$(get_current_role)

    cat > "$SERVICE_FILE" <<EOFSERVICE
[Unit]
Description=Spoof Tunnel (${ROLE})
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
WorkingDirectory=${INSTALL_DIR}
ExecStart=${BIN_PATH} ${ROLE} -c "${CONFIG_PATH}"
Restart=always
RestartSec=5
LimitNOFILE=65535
AmbientCapabilities=CAP_NET_RAW CAP_NET_ADMIN
CapabilityBoundingSet=CAP_NET_RAW CAP_NET_ADMIN

[Install]
WantedBy=multi-user.target
EOFSERVICE

    systemctl daemon-reload
    msg_info "Systemd service sakhte shod."
}

# ──────────────── Tunnel Management ────────────────

tunnel_management_menu() {
    while true; do
        print_banner
        echo -e "${BLUE}╔══════════════════════════════════════════╗${NC}"
        echo -e "${BLUE}║         ${WHITE}Modiriat Tunnel${BLUE}                   ║${NC}"
        echo -e "${BLUE}╚══════════════════════════════════════════╝${NC}"
        echo ""

        if ! is_installed; then
            msg_err "Spoof Tunnel nasb nashode ast! Aval nasb konid."
            read -rp "Enter bezanid..." _
            return
        fi

        local role
        role=$(get_current_role)
        local status_text status_color
        if systemctl is-active --quiet "$SERVICE_NAME" 2>/dev/null; then
            status_text="FAAL"
            status_color="${GREEN}"
        else
            status_text="GHEIR FAAL"
            status_color="${RED}"
        fi

        echo -e "  ${GRAY}Role:   ${CYAN}${role}${NC}"
        echo -e "  ${GRAY}Status: ${status_color}${status_text}${NC}"
        echo ""
        line

        echo -e "  ${CYAN}1) ${GREEN}Start   ${GRAY}- Shoru tunnel${NC}"
        echo -e "  ${CYAN}2) ${YELLOW}Stop    ${GRAY}- Tavagof tunnel${NC}"
        echo -e "  ${CYAN}3) ${ORANGE}Restart ${GRAY}- Restart tunnel${NC}"
        echo -e "  ${CYAN}4) ${MAGENTA}Status  ${GRAY}- Vaziat service${NC}"
        echo -e "  ${CYAN}5) ${WHITE}Enable  ${GRAY}- Faal sazi auto-start${NC}"
        echo -e "  ${CYAN}6) ${WHITE}Disable ${GRAY}- Gheir faal sazi auto-start${NC}"
        echo -e "  ${CYAN}0) ${RED}Bazgasht${NC}"
        echo ""
        read -rp "    Entekhab: " CHOICE

        case "$CHOICE" in
            1)
                systemctl start "$SERVICE_NAME" 2>/dev/null && msg_info "Tunnel shoru shod." || msg_err "Khata dar shoru tunnel!"
                sleep 2
                ;;
            2)
                systemctl stop "$SERVICE_NAME" 2>/dev/null && msg_info "Tunnel motevagef shod." || msg_err "Khata dar tavagof tunnel!"
                sleep 1
                ;;
            3)
                systemctl restart "$SERVICE_NAME" 2>/dev/null && msg_info "Tunnel restart shod." || msg_err "Khata dar restart tunnel!"
                sleep 2
                ;;
            4)
                echo ""
                systemctl status "$SERVICE_NAME" --no-pager 2>/dev/null || msg_err "Service yaft nashod."
                echo ""
                read -rp "Enter bezanid..." _
                ;;
            5)
                systemctl enable "$SERVICE_NAME" 2>/dev/null && msg_info "Auto-start faal shod." || msg_err "Khata!"
                sleep 1
                ;;
            6)
                systemctl disable "$SERVICE_NAME" 2>/dev/null && msg_info "Auto-start gheir faal shod." || msg_err "Khata!"
                sleep 1
                ;;
            0) return ;;
            *) msg_err "Entekhab namotabar!" ; sleep 1 ;;
        esac
    done
}

# ──────────────── Log Viewer ────────────────

view_logs() {
    print_banner
    echo -e "${PINK}╔══════════════════════════════════════════╗${NC}"
    echo -e "${PINK}║            ${WHITE}Log Tunnel${PINK}                     ║${NC}"
    echo -e "${PINK}╚══════════════════════════════════════════╝${NC}"
    echo ""

    if ! is_installed; then
        msg_err "Spoof Tunnel nasb nashode ast!"
        read -rp "Enter bezanid..." _
        return
    fi

    local role
    role=$(get_current_role)

    # Check if tunnel is active
    if systemctl is-active --quiet "$SERVICE_NAME" 2>/dev/null; then
        msg_info "Tunnel FAAL ast (Role: ${role})"
    else
        msg_err "Tunnel GHEIR FAAL ast (Role: ${role})"
    fi

    echo ""
    line
    msg_warn "Namayesh 50 khat akhar log (Ctrl+C baraye khorooj):"
    echo ""

    journalctl -u "$SERVICE_NAME" -n 50 --no-pager 2>/dev/null | while IFS= read -r logline; do
        if echo "$logline" | grep -qiE "error|fail|fatal|panic|crash"; then
            echo -e "${RED}  ${logline}${NC}"
        elif echo "$logline" | grep -qiE "warn|timeout|retry|retransmit"; then
            echo -e "${YELLOW}  ${logline}${NC}"
        elif echo "$logline" | grep -qiE "start|connect|session|init|listen|established|success|running|ready"; then
            echo -e "${GREEN}  ${logline}${NC}"
        else
            echo -e "${GRAY}  ${logline}${NC}"
        fi
    done

    echo ""
    line
    echo -e "${CYAN}[?] Namayesh live log? (y/n):${NC}"
    read -rp "    > " LIVE
    if [[ "$LIVE" == "y" || "$LIVE" == "Y" ]]; then
        msg_warn "Ctrl+C baraye khorooj az live log..."
        echo ""
        journalctl -u "$SERVICE_NAME" -f --no-pager 2>/dev/null | while IFS= read -r logline; do
            if echo "$logline" | grep -qiE "error|fail|fatal|panic|crash"; then
                echo -e "${RED}  ${logline}${NC}"
            elif echo "$logline" | grep -qiE "warn|timeout|retry|retransmit"; then
                echo -e "${YELLOW}  ${logline}${NC}"
            elif echo "$logline" | grep -qiE "start|connect|session|init|listen|established|success|running|ready"; then
                echo -e "${GREEN}  ${logline}${NC}"
            else
                echo -e "${GRAY}  ${logline}${NC}"
            fi
        done
    fi

    echo ""
    read -rp "Enter bezanid..." _
}

# ──────────────── Show Config ────────────────

show_config() {
    print_banner
    echo -e "${CYAN}╔══════════════════════════════════════════╗${NC}"
    echo -e "${CYAN}║         ${WHITE}Config Feli${CYAN}                       ║${NC}"
    echo -e "${CYAN}╚══════════════════════════════════════════╝${NC}"
    echo ""

    if ! is_installed; then
        msg_err "Spoof Tunnel nasb nashode ast!"
        read -rp "Enter bezanid..." _
        return
    fi

    echo -e "${GRAY}File: ${CONFIG_PATH}${NC}"
    echo ""
    line

    # Parse and display config nicely
    local role transport_type listen_addr listen_port
    role=$(get_current_role)
    transport_type=$(grep -o '"type"[[:space:]]*:[[:space:]]*"[^"]*"' "$CONFIG_PATH" | head -1 | grep -o '"[^"]*"$' | tr -d '"')
    listen_addr=$(grep -o '"address"[[:space:]]*:[[:space:]]*"[^"]*"' "$CONFIG_PATH" | head -1 | grep -o '"[^"]*"$' | tr -d '"')
    listen_port=$(grep -o '"port"[[:space:]]*:[[:space:]]*[0-9]*' "$CONFIG_PATH" | head -1 | grep -o '[0-9]*$')

    echo -e "  ${YELLOW}Mode:${NC}           ${GREEN}${role}${NC}"
    echo -e "  ${YELLOW}Transport:${NC}      ${GREEN}${transport_type}${NC}"
    echo -e "  ${YELLOW}Listen:${NC}         ${GREEN}${listen_addr}:${listen_port}${NC}"

    if [[ "$role" == "client" ]]; then
        local server_addr server_port
        server_addr=$(grep -A2 '"server"' "$CONFIG_PATH" | grep '"address"' | grep -o '"[^"]*"$' | tr -d '"' 2>/dev/null)
        server_port=$(grep -A3 '"server"' "$CONFIG_PATH" | grep '"port"' | grep -o '[0-9]*$' 2>/dev/null)
        echo -e "  ${YELLOW}Kharej:${NC}         ${GREEN}${server_addr}:${server_port}${NC}"
    fi

    local spoof_src peer_spoof
    spoof_src=$(grep '"source_ip"' "$CONFIG_PATH" | grep -o '"[^"]*"$' | tr -d '"' 2>/dev/null)
    peer_spoof=$(grep '"peer_spoof_ip"' "$CONFIG_PATH" | grep -o '"[^"]*"$' | tr -d '"' 2>/dev/null)
    echo -e "  ${YELLOW}Spoof SRC:${NC}      ${GREEN}${spoof_src}${NC}"
    echo -e "  ${YELLOW}Peer Spoof:${NC}     ${GREEN}${peer_spoof}${NC}"

    if [[ "$role" == "server" ]]; then
        local client_real
        client_real=$(grep '"client_real_ip"' "$CONFIG_PATH" | grep -o '"[^"]*"$' | tr -d '"' 2>/dev/null)
        echo -e "  ${YELLOW}Iran IP:${NC}        ${GREEN}${client_real}${NC}"
    fi

    echo ""
    line
    echo -e "${GRAY}Config kamel:${NC}"
    echo ""
    cat "$CONFIG_PATH"
    echo ""
    read -rp "Enter bezanid..." _
}

# ──────────────── Edit Config ────────────────

edit_config() {
    print_banner
    echo -e "${ORANGE}╔══════════════════════════════════════════╗${NC}"
    echo -e "${ORANGE}║         ${WHITE}Virayesh Config${ORANGE}                   ║${NC}"
    echo -e "${ORANGE}╚══════════════════════════════════════════╝${NC}"
    echo ""

    if ! is_installed; then
        msg_err "Spoof Tunnel nasb nashode ast!"
        read -rp "Enter bezanid..." _
        return
    fi

    if command -v nano &>/dev/null; then
        nano "$CONFIG_PATH"
    elif command -v vi &>/dev/null; then
        vi "$CONFIG_PATH"
    else
        msg_err "Hich editor yaft nashod. Config ra dasti virayesh konid:"
        echo -e "  ${CYAN}${CONFIG_PATH}${NC}"
        read -rp "Enter bezanid..." _
        return
    fi

    msg_warn "Agar config taghir kard, tunnel ra restart konid."
    read -rp "Enter bezanid..." _
}

# ──────────────── Regenerate Keys ────────────────

regenerate_keys() {
    print_banner
    echo -e "${MAGENTA}╔══════════════════════════════════════════╗${NC}"
    echo -e "${MAGENTA}║       ${WHITE}Tolid Kelid Jadid${MAGENTA}                  ║${NC}"
    echo -e "${MAGENTA}╚══════════════════════════════════════════╝${NC}"
    echo ""

    if ! [[ -f "$BIN_PATH" ]]; then
        msg_err "Binary yaft nashod! Aval nasb konid."
        read -rp "Enter bezanid..." _
        return
    fi

    local KEY_OUTPUT
    KEY_OUTPUT=$("$BIN_PATH" generate-keys 2>&1)

    echo -e "${GREEN}$KEY_OUTPUT${NC}"
    echo ""
    line
    msg_warn "In kelid ha ra yaddash konid va dar config har do server gharar dahid."
    msg_warn "Public Key in server -> peer_public_key server moghabel"
    echo ""
    read -rp "Enter bezanid..." _
}

# ──────────────── Uninstall ────────────────

uninstall_tunnel() {
    print_banner
    echo -e "${RED}╔══════════════════════════════════════════╗${NC}"
    echo -e "${RED}║           ${WHITE}Hazf Spoof Tunnel${RED}               ║${NC}"
    echo -e "${RED}╚══════════════════════════════════════════╝${NC}"
    echo ""

    if ! is_installed; then
        msg_err "Spoof Tunnel nasb nashode ast!"
        read -rp "Enter bezanid..." _
        return
    fi

    echo -e "${RED}[!] HOSHDAR: Tamam file ha va config hazf khahad shod!${NC}"
    echo -e "${CYAN}[?] Aya motmaen hastid? (y/n):${NC}"
    read -rp "    > " CONFIRM
    if [[ "$CONFIRM" != "y" && "$CONFIRM" != "Y" ]]; then
        msg_warn "Laghv shod."
        read -rp "Enter bezanid..." _
        return
    fi

    uninstall_tunnel_silent

    msg_info "Spoof Tunnel ba movafaghiat hazf shod."
    read -rp "Enter bezanid..." _
}

uninstall_tunnel_silent() {
    systemctl stop "$SERVICE_NAME" 2>/dev/null || true
    systemctl disable "$SERVICE_NAME" 2>/dev/null || true
    rm -f "$SERVICE_FILE"
    systemctl daemon-reload 2>/dev/null || true
    rm -rf "$INSTALL_DIR"
}

# ──────────────── Main Menu ────────────────

main_menu() {
    check_root
    while true; do
        print_banner

        # Show status line if installed
        if is_installed; then
            local role status_text status_color
            role=$(get_current_role)
            if systemctl is-active --quiet "$SERVICE_NAME" 2>/dev/null; then
                status_text="FAAL"
                status_color="${GREEN}"
            else
                status_text="GHEIR FAAL"
                status_color="${RED}"
            fi
            echo -e "  ${GRAY}Nasb shode: ${CYAN}${role} ${GRAY}| Vaziat: ${status_color}${status_text}${NC}"
        else
            echo -e "  ${GRAY}Vaziat: ${YELLOW}Nasb nashode${NC}"
        fi
        echo ""
        line

        echo -e "  ${CYAN}1) ${YELLOW}⚡ ${WHITE}Test Spoof Packet        ${GRAY}(Ghabl az tunnel test konid)${NC}"
        echo -e "  ${CYAN}2) ${GREEN}📦 ${WHITE}Nasb Tunnel              ${GRAY}(Download + Config + Service)${NC}"
        echo -e "  ${CYAN}3) ${BLUE}🔧 ${WHITE}Modiriat Tunnel          ${GRAY}(Start/Stop/Restart/Status)${NC}"
        echo -e "  ${CYAN}4) ${PINK}📋 ${WHITE}Namayesh Log             ${GRAY}(Log rangi tunnel)${NC}"
        echo -e "  ${CYAN}5) ${MAGENTA}📄 ${WHITE}Namayesh Config          ${GRAY}(Config feli)${NC}"
        echo -e "  ${CYAN}6) ${ORANGE}✏️  ${WHITE}Virayesh Config          ${GRAY}(Edit config.json)${NC}"
        echo -e "  ${CYAN}7) ${CYAN}🔑 ${WHITE}Tolid Kelid Jadid        ${GRAY}(Generate new keys)${NC}"
        echo -e "  ${CYAN}8) ${RED}🗑️  ${WHITE}Hazf Tunnel              ${GRAY}(Uninstall)${NC}"
        echo -e "  ${CYAN}0) ${GRAY}❌ ${WHITE}Khorooj${NC}"
        echo ""
        line
        read -rp "    Entekhab: " CHOICE

        case "$CHOICE" in
            1) spoof_test_menu ;;
            2) install_tunnel ;;
            3) tunnel_management_menu ;;
            4) view_logs ;;
            5) show_config ;;
            6) edit_config ;;
            7) regenerate_keys ;;
            8) uninstall_tunnel ;;
            0)
                echo ""
                msg_info "Khodahafez!"
                exit 0
                ;;
            *)
                msg_err "Entekhab namotabar!"
                sleep 1
                ;;
        esac
    done
}

# ──────────────── Entry Point ────────────────
main_menu
