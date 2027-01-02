#!/bin/sh
# Demo sunucusu komutları. Kurulum: deploy/KURULUM.md
# Ayar dosyası DEMO_ENV ile değiştirilebilir (varsayılan /etc/sonlokma/demo.env).
set -eu
cd "$(dirname "$0")/.."
file=${DEMO_ENV:-/etc/sonlokma/demo.env}

usage() {
  echo "Kullanım: sh deploy/demo.sh init|check|start|seed|status|logs|stop" >&2
  exit 2
}

init() {
  if [ -e "$file" ]; then echo "$file zaten var, değiştirilmedi." >&2; exit 1; fi
  umask 077
  mkdir -p "$(dirname "$file")"
  secret() { openssl rand -hex 32; }
  db=$(secret); runtime=$(secret); jwt=$(secret); otp=$(secret); qr=$(secret)
  cat > "$file" <<EOF
# Doldurulacak alanlar. Değerleri tek tırnak içinde bırakın.
SMTP_HOST=''
SMTP_PORT='587'
SMTP_USER=''
SMTP_PASSWORD=''
SMTP_FROM=''

# Demo hesapları: birbirinden farklı, ekibin açabildiği üç e-posta kutusu.
DEMO_CUSTOMER_EMAIL=''
DEMO_BUSINESS_EMAIL=''
DEMO_ADMIN_EMAIL=''

# iyzico sandbox anahtarları. Gerçekleri gelene kadar bu geçici değerlerle açılır, iyzico ödemesi çalışmaz.
DEMO_IYZICO_API_KEY='sandbox-gecici-api'
DEMO_IYZICO_SECRET_KEY='sandbox-gecici-secret'
DEMO_BANK_TRANSFER_ENABLED='false'

# iyzico hazır olana kadar para çekmeyen deneme ödemesi. iyzico bağlanınca 'false' yapın.
DEMO_PAYMENT_ENABLED='true'

DEMO_HOST='sonlokma.truncgil.com'
BACKEND_PORT='3301'

# Otomatik üretildi. Değiştirmeyin ve paylaşmayın.
POSTGRES_PASSWORD='$db'
RUNTIME_DB_PASSWORD='$runtime'
JWT_SECRET='$jwt'
OTP_SECRET='$otp'
QR_SECRET='$qr'
EOF
  echo "$file oluşturuldu. Boş alanları doldurun."
}

load() {
  [ -r "$file" ] || { echo "$file okunamadı. Önce init çalıştırın." >&2; exit 1; }
  set -a
  . "$file"
  DATABASE_URL="postgresql://sonlokma:$POSTGRES_PASSWORD@db:5432/sonlokma_demo"
  DEMO_IYZICO_CALLBACK_URL="https://$DEMO_HOST/api/v1/payments/callback"
  COMPOSE_PROJECT_NAME=sonlokma-demo
  set +a
  empty=
  for key in SMTP_HOST SMTP_USER SMTP_PASSWORD SMTP_FROM \
    DEMO_CUSTOMER_EMAIL DEMO_BUSINESS_EMAIL DEMO_ADMIN_EMAIL; do
    eval "value=\${$key:-}"
    [ -n "$value" ] || empty="$empty $key"
  done
  if [ -n "$empty" ]; then echo "Boş alanlar:$empty" >&2; exit 1; fi
}

dc() {
  docker compose --env-file /dev/null -p sonlokma-demo -f docker-compose.yml \
    -f docker-compose.staging.yml -f docker-compose.demo.yml "$@"
}

[ $# -eq 1 ] || usage
case $1 in
  init) init ;;
  check) load; node deploy/demo-preflight.mjs ;;
  start)
    load
    node deploy/demo-preflight.mjs
    dc up --build --wait --wait-timeout 300
    echo "Backend hazır: http://127.0.0.1:$BACKEND_PORT/health" ;;
  seed)
    load
    node deploy/demo-preflight.mjs
    DEMO_SEED_CONFIRM=sonlokma_demo dc --profile fixtures run --build --rm --no-deps seed ;;
  status) load; dc ps --all ;;
  logs) load; dc logs --tail 100 backend ;;
  stop) load; dc stop ;;
  *) usage ;;
esac
