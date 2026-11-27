#!/usr/bin/env bash
# Задание 6. Построение цепочки сертификатов:
#   RBPO Root CA  ->  RBPO Issuing CA (выдан курсом, courseca.p12)
#                 ->  собственный промежуточный CA (Salikov Intermediate CA <номер билета>)
#                 ->  собственный TLS-сертификат сервиса (localhost)
#
# Использование:
#   STUDENT_ID=<полный номер студ. билета> ./scripts/gen-certs.sh
#
# Входные файлы (выдаются в материалах курса), по умолчанию в каталоге certs/:
#   certs/root-ca.crt   — корневой сертификат RBPO Root CA (PEM или DER)
#   certs/courseca.p12  — PKCS12-хранилище RBPO Issuing CA, alias courseca, пароль courseCAPass
#
# Результат в certs/out/:
#   student-ca.p12  — ключ и цепочка собственного промежуточного CA
#   server.p12      — ключ и полная цепочка TLS-сертификата (используется Spring Boot)
#   *.crt           — сертификаты в PEM для проверки и импорта
set -euo pipefail

cd "$(dirname "$0")/.."

: "${STUDENT_ID:?Укажите полный номер студенческого билета: STUDENT_ID=... ./scripts/gen-certs.sh}"

ROOT_CRT="${ROOT_CRT:-certs/root-ca.crt}"
COURSE_P12="${COURSE_P12:-certs/courseca.p12}"
COURSE_ALIAS="${COURSE_ALIAS:-courseca}"
COURSE_PASS="${COURSE_PASS:-courseCAPass}"

# Пароли собственных хранилищ. Для сервера тот же пароль задаётся в application.properties
# (переменная окружения SSL_KEYSTORE_PASSWORD).
CA_PASS="${CA_PASS:-studentCAPass}"
SERVER_PASS="${SSL_KEYSTORE_PASSWORD:-serverTlsPass}"

CA_ALIAS="salikov-ca"
SERVER_ALIAS="salikov-tls"
CA_DNAME="CN=Salikov Intermediate CA ${STUDENT_ID}, OU=RBPO ${STUDENT_ID}, O=MTUCI, L=Moscow, C=RU"
SERVER_DNAME="CN=localhost, OU=RBPO Lab6 ${STUDENT_ID}, O=MTUCI, L=Moscow, C=RU"

EXPECTED_ROOT_FP="9A:D6:EC:24:B4:E6:18:A8:2C:4B:F7:E1:9C:8A:F3:F4:E0:22:68:03:A3:97:74:5C:98:79:F7:DC:06:11:36:DF"
EXPECTED_ISSUING_FP="CB:5A:38:65:37:04:ED:D8:FA:96:4E:89:7E:FE:53:C4:9C:BD:1B:5C:C4:E2:88:F3:73:0F:92:FB:FC:76:E6:7F"

OUT=certs/out
mkdir -p "$OUT"
rm -f "$OUT"/*

for f in "$ROOT_CRT" "$COURSE_P12"; do
  [[ -f "$f" ]] || { echo "Нет файла $f (см. комментарий в начале скрипта)" >&2; exit 1; }
done

sha256_of() { openssl x509 -in "$1" -noout -fingerprint -sha256 | cut -d= -f2; }

# ---------- 0. Исходные сертификаты и проверка отпечатков ----------
if openssl x509 -in "$ROOT_CRT" -noout 2>/dev/null; then
  openssl x509 -in "$ROOT_CRT" -out "$OUT/rbpo-root-ca.crt"
else
  openssl x509 -inform DER -in "$ROOT_CRT" -out "$OUT/rbpo-root-ca.crt"
fi
keytool -exportcert -rfc -keystore "$COURSE_P12" -storetype PKCS12 -storepass "$COURSE_PASS" \
  -alias "$COURSE_ALIAS" -file "$OUT/rbpo-issuing-ca.crt" >/dev/null

check_fp() {
  local got; got=$(sha256_of "$2")
  if [[ "$got" != "$3" ]]; then
    echo "ОШИБКА: отпечаток $1 не совпадает: $got" >&2; exit 1
  fi
  echo "[ok] $1 SHA-256 = $got"
}
check_fp "RBPO Root CA" "$OUT/rbpo-root-ca.crt" "$EXPECTED_ROOT_FP"
check_fp "RBPO Issuing CA" "$OUT/rbpo-issuing-ca.crt" "$EXPECTED_ISSUING_FP"
openssl verify -CAfile "$OUT/rbpo-root-ca.crt" "$OUT/rbpo-issuing-ca.crt"

# Срок собственных сертификатов не должен выходить за срок действия издателя.
days_left() {
  local end; end=$(openssl x509 -in "$1" -noout -enddate | cut -d= -f2)
  echo $(( ( $(date -d "$end" +%s) - $(date +%s) ) / 86400 - 1 ))
}
min() { (( $1 < $2 )) && echo "$1" || echo "$2"; }
ISSUING_LEFT=$(days_left "$OUT/rbpo-issuing-ca.crt")
CA_DAYS=$(min 1095 "$ISSUING_LEFT")      # промежуточный CA: до 3 лет
SERVER_DAYS=$(min 365 "$CA_DAYS")        # TLS-сертификат: до 1 года

# Корневой CA делаем доверенным в обоих наших хранилищах, чтобы keytool смог
# проверить цепочку при импорте ответа на запрос сертификата.
for ks in "$OUT/student-ca.p12:$CA_PASS" "$OUT/server.p12:$SERVER_PASS"; do
  keytool -importcert -noprompt -trustcacerts -alias rbpo-root-ca -file "$OUT/rbpo-root-ca.crt" \
    -keystore "${ks%%:*}" -storetype PKCS12 -storepass "${ks##*:}" >/dev/null
done

# ---------- 1. Собственный промежуточный CA ----------
keytool -genkeypair -alias "$CA_ALIAS" -keyalg EC -groupname secp384r1 -sigalg SHA384withECDSA \
  -dname "$CA_DNAME" -validity "$CA_DAYS" \
  -keystore "$OUT/student-ca.p12" -storetype PKCS12 -storepass "$CA_PASS"

keytool -certreq -alias "$CA_ALIAS" -keystore "$OUT/student-ca.p12" -storepass "$CA_PASS" \
  -file "$OUT/student-ca.csr"

# Подписываем запрос ключом RBPO Issuing CA (courseca)
keytool -gencert -rfc -alias "$COURSE_ALIAS" -keystore "$COURSE_P12" -storetype PKCS12 \
  -storepass "$COURSE_PASS" -keypass "$COURSE_PASS" \
  -infile "$OUT/student-ca.csr" -outfile "$OUT/student-ca.crt" -validity "$CA_DAYS" \
  -ext BasicConstraints:critical=ca:true,pathlen:0 \
  -ext KeyUsage:critical=keyCertSign,cRLSign

cat "$OUT/student-ca.crt" "$OUT/rbpo-issuing-ca.crt" "$OUT/rbpo-root-ca.crt" > "$OUT/student-ca-chain.pem"
keytool -importcert -noprompt -alias "$CA_ALIAS" -file "$OUT/student-ca-chain.pem" \
  -keystore "$OUT/student-ca.p12" -storepass "$CA_PASS"

# ---------- 2. Собственный конечный (TLS) сертификат ----------
SAN="SubjectAlternativeName=dns:localhost,ip:127.0.0.1,ip:0:0:0:0:0:0:0:1"
keytool -genkeypair -alias "$SERVER_ALIAS" -keyalg EC -groupname secp256r1 -sigalg SHA256withECDSA \
  -dname "$SERVER_DNAME" -validity "$SERVER_DAYS" -ext "$SAN" \
  -keystore "$OUT/server.p12" -storetype PKCS12 -storepass "$SERVER_PASS"

keytool -certreq -alias "$SERVER_ALIAS" -keystore "$OUT/server.p12" -storepass "$SERVER_PASS" \
  -ext "$SAN" -file "$OUT/server.csr"

# Подписываем собственным промежуточным CA
keytool -gencert -rfc -alias "$CA_ALIAS" -keystore "$OUT/student-ca.p12" -storepass "$CA_PASS" \
  -infile "$OUT/server.csr" -outfile "$OUT/server.crt" -validity "$SERVER_DAYS" \
  -ext BasicConstraints:critical=ca:false \
  -ext KeyUsage:critical=digitalSignature \
  -ext ExtendedKeyUsage=serverAuth \
  -ext "$SAN"

cat "$OUT/server.crt" "$OUT/student-ca.crt" "$OUT/rbpo-issuing-ca.crt" "$OUT/rbpo-root-ca.crt" \
  > "$OUT/server-chain.pem"
keytool -importcert -noprompt -alias "$SERVER_ALIAS" -file "$OUT/server-chain.pem" \
  -keystore "$OUT/server.p12" -storepass "$SERVER_PASS"

# Корневой сертификат в server.p12 не нужен как trustedCertEntry — Tomcat отдаёт цепочку из ключевой записи
keytool -delete -alias rbpo-root-ca -keystore "$OUT/server.p12" -storepass "$SERVER_PASS"

# ---------- Проверка ----------
echo
echo "Проверка цепочки openssl:"
openssl verify -CAfile "$OUT/rbpo-root-ca.crt" \
  -untrusted <(cat "$OUT/rbpo-issuing-ca.crt" "$OUT/student-ca.crt") "$OUT/server.crt"
echo
keytool -list -v -keystore "$OUT/server.p12" -storepass "$SERVER_PASS" \
  | grep -E "Alias name|Псевдоним|Certificate chain length|Длина цепочки|Owner:|Владелец:|Issuer:|Издатель:|SHA256:"
echo
echo "Готово: $OUT/server.p12 (alias $SERVER_ALIAS), срок CA $CA_DAYS дн., TLS $SERVER_DAYS дн."
