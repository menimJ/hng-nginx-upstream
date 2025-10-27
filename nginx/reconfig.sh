#!/usr/bin/env sh
set -e
PORT="${PORT:-3000}"

gen() {
  cat > /etc/nginx/nginx.conf <<EOF
worker_processes auto;
events { worker_connections 1024; }
http {
  upstream backend {
    server app_blue:${PORT} $1;
    server app_green:${PORT} $2;
    keepalive 32;
  }

  proxy_connect_timeout 500ms;
  proxy_read_timeout    1s;
  proxy_send_timeout    1s;
  proxy_next_upstream       error timeout http_500 http_502 http_503 http_504;
  proxy_next_upstream_tries 2;

  proxy_pass_header X-App-Pool;
  proxy_pass_header X-Release-Id;

  access_log /var/log/nginx/access.log;
  error_log  /var/log/nginx/error.log warn;

  server {
    listen 80;
    location / {
      proxy_http_version 1.1;
      proxy_set_header Host              $host;
      proxy_set_header X-Forwarded-For   $proxy_add_x_forwarded_for;
      proxy_set_header X-Forwarded-Proto $scheme;
      proxy_set_header Connection        "";
      proxy_pass http://backend;
    }
    location = /healthz { return 200 "ok\n"; }
  }
}
EOF
}

if [ "${ACTIVE_POOL}" = "green" ]; then
  gen "backup" ""
else
  gen "" "backup"
fi

nginx -t
nginx -s reload
echo "Reloaded nginx with ACTIVE_POOL=${ACTIVE_POOL} (PORT=${PORT})"
