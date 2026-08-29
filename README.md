# tunnel-registry

A registry-driven manager for named SSH tunnels. Each tunnel is declared once
and then opened or closed by name; pid files and logs live under a state
directory so repeated invocations stay idempotent.

## Quick start

```sh
git clone https://github.com/yhatiy/tunnel-registry
cd tunnel-registry
./bin/tunnel check
./bin/tunnel start db
./bin/tunnel status
```

```text
db      10.0.0.31:5432 -> 127.0.0.1:15432
redis   10.0.0.31:6379 -> 127.0.0.1:16379

db               running (pid 4812)
redis            stopped
```

## Registry format

The registry is a YAML document holding a single `tunnels:` list. Every entry
is a flat map of scalars; `name`, `host`, `port` and `local` are required and
`user` is optional.

```yaml
tunnels:
  - name: db
    host: 10.0.0.31
    port: 5432
    local: 15432
    user: deploy
```

`local` is the port bound on 127.0.0.1. Ports must fall in 1..65535 and names
must be unique; `tunnel check` reports every violation before anything starts.

## Commands

| Command | Effect |
| --- | --- |
| `tunnel list` | print name, target and local bind per entry |
| `tunnel check` | validate the registry, exit 1 on any problem |
| `tunnel start <name>` | fork `ssh -N -L`, record the pid |
| `tunnel stop <name>` | terminate the pid and drop the pid file |
| `tunnel status [name]` | report running or stopped |

## How it works

The script sources `lib/registry.sh`, which reads the YAML with awk: a line
starting `- name:` opens an entry and the following indented `key: value`
lines fill it. `start` launches `ssh -N -o ExitOnForwardFailure=yes` in the
background, writes the pid under `TUNNEL_RUN_DIR`, and confirms the process is
still alive before reporting success. `stop` sends SIGTERM, waits up to five
seconds, then falls back to SIGKILL. `status` derives state from the pid file
plus `kill -0`, so stale files are cleaned up on the next call.

## Development

```sh
./tests/run_tests.sh
```

The harness puts a stub `ssh` on PATH that sleeps instead of connecting, so the
suite never touches the network. Every script starts with
`#!/usr/bin/env bash` and is expected to pass `bash -n` and
`shellcheck -S error`.

## Limitations

There is no reconnect logic: a dropped session leaves a stopped tunnel until
the next `start`. ControlMaster reuse is not configured, and because the
registry is parsed line by line, values must stay single-line scalars. The
project is released under the MIT license.
