#!/bin/sh
set -eu
: "${CLIENT_UUID:?CLIENT_UUID required}"
: "${WS_PATH:?WS_PATH required}"
PORT="${PORT:-8080}"

inbound() {
  # $1 port, $2 streamSettings json
  cat <<EOF
    {
      "port": $1,
      "listen": "127.0.0.1",
      "protocol": "vless",
      "settings": {"clients": [{"id": "${CLIENT_UUID}", "flow": ""}], "decryption": "none"},
      "streamSettings": $2,
      "sniffing": {"enabled": true, "destOverride": ["http", "tls", "quic"], "routeOnly": true}
    }
EOF
}

SOCKOPT='{"tcpFastOpen": true, "tcpKeepAliveInterval": 30, "tcpCongestion": "bbr"}'
{
  echo '{'
  echo '  "log": {"loglevel": "warning"},'
  echo '  "dns": {"servers": ["https://dns.google/dns-query", "1.1.1.1"], "queryStrategy": "UseIPv4"},'
  echo '  "inbounds": ['
  inbound 10001 "{\"network\": \"xhttp\", \"security\": \"none\", \"xhttpSettings\": {\"path\": \"/${WS_PATH}-x\", \"mode\": \"packet-up\", \"xPaddingBytes\": \"100-1000\"}, \"sockopt\": ${SOCKOPT}}"
  echo '    ,'
  inbound 10002 "{\"network\": \"ws\", \"security\": \"none\", \"wsSettings\": {\"path\": \"/${WS_PATH}-w\"}, \"sockopt\": ${SOCKOPT}}"
  echo '    ,'
  inbound 10003 "{\"network\": \"xhttp\", \"security\": \"none\", \"xhttpSettings\": {\"path\": \"/${WS_PATH}-y\", \"mode\": \"packet-up\", \"xPaddingBytes\": \"100-500\", \"scMaxEachPostBytes\": \"131072-262144\", \"scMinPostsIntervalMs\": \"10-30\"}, \"sockopt\": ${SOCKOPT}}"
  echo '  ],'
  echo "  \"outbounds\": [{\"protocol\": \"freedom\", \"streamSettings\": {\"sockopt\": {\"tcpFastOpen\": true, \"tcpKeepAliveInterval\": 30, \"tcpCongestion\": \"bbr\", \"domainStrategy\": \"UseIPv4\"}}}]"
  echo '}'
} > /tmp/config.json

cat > /tmp/nginx.conf <<EOF
worker_processes 1;
pid /tmp/nginx.pid;
error_log /dev/stderr warn;
events { worker_connections 1024; }
http {
  access_log off;
  client_body_temp_path /tmp/nginx-client-body;
  proxy_temp_path /tmp/nginx-proxy;
  fastcgi_temp_path /tmp/nginx-fastcgi;
  uwsgi_temp_path /tmp/nginx-uwsgi;
  scgi_temp_path /tmp/nginx-scgi;
  tcp_nodelay on;
  sendfile on;
  gzip off;
  client_max_body_size 0;
  proxy_buffering off;
  proxy_request_buffering off;
  proxy_http_version 1.1;
  proxy_set_header Host \$host;
  proxy_set_header X-Real-IP \$remote_addr;
  proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
  proxy_set_header X-Forwarded-Proto \$scheme;
  proxy_connect_timeout 60s;
  proxy_send_timeout 86400s;
  proxy_read_timeout 86400s;
  server {
    listen ${PORT};
    server_name _;
    location / {
      return 404;
    }
    location /${WS_PATH}-x {
      proxy_pass http://127.0.0.1:10001;
      proxy_set_header Connection "";
      proxy_socket_keepalive on;
      chunked_transfer_encoding on;
    }
    location /${WS_PATH}-y {
      proxy_pass http://127.0.0.1:10003;
      proxy_set_header Connection "";
      proxy_socket_keepalive on;
      chunked_transfer_encoding on;
    }
    location /${WS_PATH}-w {
      proxy_pass http://127.0.0.1:10002;
      proxy_set_header Upgrade \$http_upgrade;
      proxy_set_header Connection "upgrade";
      proxy_socket_keepalive on;
    }
  }
}
EOF

cd /usr/local/xray
./xray run -config /tmp/config.json &
XRAY_PID=$!
sleep 2
if ! kill -0 "$XRAY_PID" 2>/dev/null; then
  echo "xray failed to start" >&2
  exit 1
fi
mkdir -p /tmp/nginx-client-body /tmp/nginx-proxy /tmp/nginx-fastcgi /tmp/nginx-uwsgi /tmp/nginx-scgi
nginx -t -c /tmp/nginx.conf
exec nginx -c /tmp/nginx.conf -g 'daemon off;'
