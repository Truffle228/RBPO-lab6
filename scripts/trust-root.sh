#!/usr/bin/env bash
# Задание 6, п.3. Добавляет корневой сертификат RBPO Root CA в доверенные:
#   1) системное хранилище Linux (curl, wget, Java с -Djavax.net.ssl..., и т.д.) — нужен sudo;
#   2) NSS-базу пользователя ~/.pki/nssdb (Chrome, Chromium, Opera);
#   3) профили Firefox.
# Для 2) и 3) нужна утилита certutil: sudo apt install libnss3-tools
set -euo pipefail
cd "$(dirname "$0")/.."

ROOT="${ROOT:-certs/out/rbpo-root-ca.crt}"
NICK="RBPO Root CA"
[[ -f "$ROOT" ]] || { echo "Нет $ROOT — сначала запустите scripts/gen-certs.sh" >&2; exit 1; }

echo "SHA-256 добавляемого сертификата: $(openssl x509 -in "$ROOT" -noout -fingerprint -sha256 | cut -d= -f2)"

# 1. Системное хранилище
SYS_CRT=/usr/local/share/ca-certificates/rbpo-root-ca.crt
if cmp -s "$ROOT" "$SYS_CRT"; then
  echo "[ok] системное хранилище (уже добавлен)"
else
  sudo install -m 644 "$ROOT" "$SYS_CRT"
  sudo update-ca-certificates
  echo "[ok] системное хранилище"
fi

# 2-3. Браузеры
if ! command -v certutil >/dev/null; then
  echo "certutil не найден: sudo apt install libnss3-tools, затем запустите скрипт снова" >&2
  exit 1
fi

add_nss() {
  certutil -D -d "sql:$1" -n "$NICK" 2>/dev/null || true
  certutil -A -d "sql:$1" -n "$NICK" -t "C,," -i "$ROOT"
  echo "[ok] $1"
}

mkdir -p "$HOME/.pki/nssdb"
[[ -f "$HOME/.pki/nssdb/cert9.db" ]] || certutil -N -d "sql:$HOME/.pki/nssdb" --empty-password
add_nss "$HOME/.pki/nssdb"

for p in "$HOME"/.mozilla/firefox/*/; do
  [[ -f "$p/cert9.db" ]] && add_nss "${p%/}"
done

echo "Перезапустите браузер и откройте https://localhost:8443/"
