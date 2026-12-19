#!/usr/bin/env python3
"""Lean edge node: download Xray-core, generate config from env, exec it.

Env: CLIENT_UUID (required), WS_PATH (required), PORT (platform-provided).
TLS is terminated by the platform edge; the inbound itself is plain HTTP.
"""
import json
import os
import sys
import urllib.request
import zipfile

XRAY_URL = "https://github.com/XTLS/Xray-core/releases/latest/download/Xray-linux-64.zip"
HERE = os.path.dirname(os.path.abspath(__file__))
BIN = os.path.join(HERE, "xray")


def ensure_binary():
    if os.path.exists(BIN):
        return
    archive = os.path.join(HERE, "xray.zip")
    print("downloading xray-core...", flush=True)
    urllib.request.urlretrieve(XRAY_URL, archive)
    with zipfile.ZipFile(archive) as zf:
        zf.extract("xray", HERE)
        for name in ("geoip.dat", "geosite.dat"):
            if name in zf.namelist():
                zf.extract(name, HERE)
    os.chmod(BIN, 0o755)
    os.remove(archive)


def main():
    uuid = os.environ.get("CLIENT_UUID", "")
    path = os.environ.get("WS_PATH", "").strip("/")
    port = int(os.environ.get("PORT", "8080"))
    if not uuid or not path:
        sys.exit("CLIENT_UUID and WS_PATH env vars are required")

    ensure_binary()
    sockopt = {"tcpFastOpen": True, "tcpKeepAliveInterval": 30,
               "tcpCongestion": "bbr"}
    config = {
        "log": {"loglevel": "warning"},
        "dns": {"servers": ["https://dns.google/dns-query", "1.1.1.1"],
                "queryStrategy": "UseIPv4"},
        "inbounds": [{
            "port": port,
            "listen": "0.0.0.0",
            "protocol": "vless",
            "settings": {
                "clients": [{"id": uuid, "flow": ""}],
                "decryption": "none",
            },
            "streamSettings": {
                "network": "xhttp",
                "security": "none",
                "xhttpSettings": {"path": f"/{path}-x", "mode": "packet-up",
                                  "xPaddingBytes": "100-1000"},
                "sockopt": sockopt,
            },
            "sniffing": {"enabled": True,
                         "destOverride": ["http", "tls", "quic"],
                         "routeOnly": True},
        }],
        "outbounds": [{
            "protocol": "freedom",
            "settings": {"domainStrategy": "UseIPv4"},
            "streamSettings": {"sockopt": sockopt},
        }],
    }
    cfg_path = os.path.join(HERE, "config.json")
    with open(cfg_path, "w") as fh:
        json.dump(config, fh)
    print(f"starting xray on :{port} path /{path}-x", flush=True)
    os.chdir(HERE)
    os.execv(BIN, [BIN, "run", "-config", cfg_path])


if __name__ == "__main__":
    main()
