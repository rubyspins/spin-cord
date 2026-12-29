# Discord message benchmark

From the repository root with the compiler in `.spinel-version` on PATH, run

```sh
gem install discordrb -v 3.8.0
mkdir -p build
spinel bench/spin.rb -o build/bench
ruby bench/run.rb build/bench
```

The driver starts a fresh process per sample. It compares discordrb's
`API::Channel.create_message` plus JSON parsing with `Client#send_message`.
The loopback server checks the path, authorization, content and disabled mentions
and returns the same JSON. Libraries encode their own optional fields.
No Discord account, external traffic, TLS, Gateway or rate limiting is involved.

Each row reports medians of five processes with 20 warmups and 1,000 serial
requests each (override `RUNS` and `N`). Startup runs from process launch to first
accepted connection. Peak RSS comes from `/usr/bin/time`. Connection counts
include warmups. Binary size covers the native client executable, excluding shared
libraries. These measure local HTTP overhead, not Discord delivery rates.

## Sample run

Shared arm64 Mac under concurrent build load, CRuby 4.0.10, Spinel 1a2e31e8db,
discordrb 3.8.0. Native executable size was 3,949,192 bytes.

| Client | Sends/s | p95 ms | Startup ms | Peak MiB | Connections |
| --- | ---: | ---: | ---: | ---: | ---: |
| discordrb | 291 | 13.51 | 1032 | 48.0 | 1020 |
| spin-cord CRuby | 314 | 14.89 | 589 | 27.3 | 1020 |
| spin-cord CRuby persistent | 551 | 7.12 | 421 | 27.5 | 1 |
| spin-cord Spinel | 569 | 7.06 | 21 | 11.4 | 1020 |
| spin-cord Spinel persistent | 502 | 8.32 | 22 | 11.0 | 1 |

The native client started faster and used less memory in both runs. Throughput
varied with background work. Reuse consistently reduced connection count,
but did not consistently improve throughput on loopback.
