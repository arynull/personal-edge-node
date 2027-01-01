# personal-edge-node

Lean edge node: a Docker image that runs
[Xray-core](https://github.com/XTLS/Xray-core) behind nginx on a single
port (`PORT`, default 8080). The Xray config is generated from environment
variables at container start; there is no panel and no persistent state.

## Run

```bash
docker build -t personal-edge-node .
docker run -p 8080:8080 \
  -e CLIENT_UUID=<uuid> \
  -e WS_PATH=<random-path> \
  personal-edge-node
```

`CLIENT_UUID` and `WS_PATH` are required (see `.env.example`); the
container refuses to start without them. TLS is terminated by the platform
edge in front of the container — the inbound itself is plain HTTP.
`main.py` is the same idea without Docker: it downloads Xray-core, writes
the config from the same env vars, and execs it.

## License

MIT
