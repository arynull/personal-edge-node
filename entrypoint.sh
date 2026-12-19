#!/bin/sh
set -eu
: "${CLIENT_UUID:?CLIENT_UUID required}"
: "${WS_PATH:?WS_PATH required}"
PORT="${PORT:-8080}"
cat > /tmp/config.json <<EOF
{
  "log": {"loglevel": "warning"},
  "dns": {"servers": ["https://dns.google/dns-query", "1.1.1.1"], "queryStrategy": "UseIPv4"},
  "inbounds": [{
    "port": ${PORT},
    "listen": "0.0.0.0",
    "protocol": "vless",
    "settings": {"clients": [{"id": "${CLIENT_UUID}", "flow": ""}], "decryption": "none"},
    "streamSettings": {
      "network": "xhttp",
      "security": "none",
      "xhttpSettings": {"path": "/${WS_PATH}-x", "mode": "packet-up", "xPaddingBytes": "100-1000"},
      "sockopt": {"tcpFastOpen": true, "tcpKeepAliveInterval": 30, "tcpCongestion": "bbr"}
    },
    "sniffing": {"enabled": true, "destOverride": ["http", "tls", "quic"], "routeOnly": true}
  }],
  "outbounds": [{
    "protocol": "freedom",
    "streamSettings": {"sockopt": {"tcpFastOpen": true, "tcpKeepAliveInterval": 30, "tcpCongestion": "bbr", "domainStrategy": "UseIPv4"}}
  }]
}
EOF
cd /usr/local/xray
exec ./xray run -config /tmp/config.json
