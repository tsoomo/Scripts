#!/usr/bin/env bash
# --- auto sudo escalation ---
if [[ $EUID -ne 0 ]]; then
  exec sudo -E "$0" "$@"
fi
# ---------------------------
set -euo pipefail

IFACE="wlp3s0"
CONF="/etc/wpa_supplicant/wpa_supplicant-${IFACE}.conf"
SERVICE="wpa_supplicant@${IFACE}"

usage() {
  cat <<EOF
Usage:
  sudo $0 add "SSID" "PASSWORD"   Add new Wi-Fi profile
  sudo $0 list                    List saved Wi-Fi profiles
  sudo $0 available               Scan and list available Wi-Fi networks
  sudo $0 start                   Start wpa_supplicant
  sudo $0 stop                    Stop wpa_supplicant
  sudo $0 restart                 Restart wpa_supplicant
  sudo $0 status                  Show wpa_supplicant status
EOF
}

require_root() {
  if [[ $EUID -ne 0 ]]; then
    echo "This command must be run as root."
    exit 1
  fi
}

check_conf() {
  if [[ ! -f "$CONF" ]]; then
    echo "Config file not found: $CONF"
    exit 1
  fi
}

cmd_add() {
  require_root
  check_conf

  local SSID="${1:-}"
  local PASS="${2:-}"

  if [[ -z "$SSID" || -z "$PASS" ]]; then
    usage
    exit 1
  fi

  if grep -q "ssid=\"${SSID}\"" "$CONF"; then
    echo "Wi-Fi profile for SSID '${SSID}' already exists."
    exit 0
  fi

  echo "Adding Wi-Fi profile for SSID: ${SSID}"

  {
    echo
    echo "# Added on $(date -Is)"
    wpa_passphrase "$SSID" "$PASS"
  } >> "$CONF"

  chmod 600 "$CONF"

  systemctl restart "$SERVICE"
  networkctl reconfigure "$IFACE" 2>/dev/null || true

  echo "Wi-Fi profile added and service restarted."
}

cmd_list() {
  check_conf
  echo "Saved Wi-Fi profiles:"
  awk '
    $1 ~ /^ssid=/ {
      gsub(/ssid=|"/, "", $1)
      print " - " $1
    }
  ' "$CONF"
}

cmd_available() {
  require_root

  if ! command -v iw >/dev/null 2>&1; then
    echo "iw command not found. Install it with:"
    echo "  sudo apt install iw"
    exit 1
  fi

  ip link set "$IFACE" up

  echo "Scanning for Wi-Fi networks..."
  iw dev "$IFACE" scan | \
    awk -F: '
      /BSS/ { mac=$2 }
      /signal:/ { sig=$2 }
      /SSID:/ {
        ssid=$2
        if (ssid != "")
          printf "SSID: %-30s Signal:%s\n", ssid, sig
      }
    ' | sort -u
}

cmd_start() {
  require_root
  systemctl start "$SERVICE"
}

cmd_stop() {
  require_root
  systemctl stop "$SERVICE"
}

cmd_restart() {
  require_root
  systemctl restart "$SERVICE"
}

cmd_status() {
  systemctl status "$SERVICE"
}

# ---- main ----

CMD="${1:-}"

case "$CMD" in
  add)
    shift
    cmd_add "$@"
    ;;
  list)
    cmd_list
    ;;
  available)
    cmd_available
    ;;
  start)
    cmd_start
    ;;
  stop)
    cmd_stop
    ;;
  restart)
    cmd_restart
    ;;
  status)
    cmd_status
    ;;
  *)
    usage
    exit 1
    ;;
esac

