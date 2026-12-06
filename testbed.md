# Testbed

This document describes the experimental environment used in the paper *Rootless Containers and Cgroups v2: Mitigating Privilege Escalation and Resource Exhaustion*, so that the experiments can be reproduced independently.

## 1. Hardware and virtualization

| Component         | Specification                                                         |
|-------------------|-----------------------------------------------------------------------|
| Hypervisor        | VirtualBox                                   |
| VM vCPUs          | 4                                                                     |
| VM RAM            | 8 GB (7.8 GiB usable)                                                 |
| VM disk           | 25 GB virtual disk, ext4 (including `/tmp`)                           |

VirtualBox snapshots are taken before all stress and failure-mode tests, to allow clean rollbacks between runs.

## 2. Operating system

| Component | Value                                                    |
|-----------|----------------------------------------------------------|
| Guest OS  | Ubuntu 22.04.5 LTS                                       |
| cgroups   | Pure v2 unified hierarchy                                |


## 3. Container engines

| Engine | Version | OCI runtime | Modes evaluated                                    |
|--------|---------|-------------|----------------------------------------------------|
| Docker | v29.10.0 | runc 1.5.3 | rootful, rootful with `userns-remap`, rootless     |
| Podman | v3.4.4  | crun 0.17   | rootful, rootful with `--userns=auto`, rootless    |

All eight configurations use native kernel overlay storage, never userspace `fuse-overlayfs`. Networking is disabled in every test (`--network=none`). Default seccomp filtering (mode 2) is active in all configurations.

## 4. Evaluated configurations

| ID | Engine | Configuration                | Isolated variable            |
|----|--------|------------------------------|------------------------------|
| A  | Docker | Rootful, default caps        | Docker baseline              |
| B  | Docker | Rootful, `--cap-drop=ALL`    | Capability hardening         |
| C  | Docker | Rootful, `userns-remap`      | UID/GID mapping only         |
| D  | Podman | Rootless                     | Daemonless rootless (crun)   |
| E  | Docker | Rootless                     | Rootless daemon (runc)       |
| F  | Podman | Rootful, default caps        | Podman baseline              |
| G  | Podman | Rootful, `--cap-drop=ALL`    | Capability hardening         |
| H  | Podman | Rootful, `--userns=auto`     | UID/GID mapping only         |

Hardened rootless variants `D_h` and `E_h` (with `--cap-drop=ALL`) are used only in the host-root file-access test.

### Verified runtime properties

Logged before benchmarking (rule R1) for each configuration:

| ID      | uid_map             | CapEff              | Cgroup depth | AppArmor     |
|---------|---------------------|---------------------|--------------|--------------|
| A       | 0 -> 0              | a80425fb            | 2            | Enforced     |
| B       | 0 -> 0              | 00000000            | 2            | Enforced     |
| C       | 0 -> 200k           | a80425fb            | 2            | Enforced     |
| D / D_h | 0 -> 1k, 1 -> 100k  | 800405fb / 0        | 6            | Unconfined   |
| E / E_h | 0 -> 1k, 1 -> 100k  | a80425fb / 0        | 5            | Unconfined   |
| F       | 0 -> 0              | 800405fb            | 3            | Enforced     |
| G       | 0 -> 0              | 00000000            | 3            | Enforced     |
| H       | 0 -> 300k           | 800405fb            | 3            | Enforced     |

- Docker default capability set: 14 capabilities (`a80425fb`). Podman default set: 11 capabilities (`800405fb`).
- Rootful Docker runs under `system.slice` with the `docker-default` AppArmor profile. Rootful Podman runs under `machine.slice` with the `containers-default-0.44.4` profile.
- Rootless engines run under `user.slice` and are unconfined, because unprivileged users cannot load AppArmor profiles.

## 5. Namespace and delegation setup

### Subordinate ID ranges

Three non-overlapping ranges avoid UID/GID collisions across configurations (`/etc/subuid` and `/etc/subgid`):

```
user:100000:65536          # rootless Podman and Docker (D, E)
dockremap:200000:65536     # rootful Docker with userns-remap (C)
containers:300000:262144   # rootful Podman with --userns=auto (H)
```

The larger `containers` range provides four 65,536-ID blocks, so concurrent `--userns=auto` containers (for example, the attacker and victim in the co-located interference test) do not exhaust available IDs.

### cgroups v2 controller delegation (rootless)

A systemd drop-in at `/etc/systemd/system/user@.service.d/delegate.conf` delegates `cpuset`, `cpu`, `io`, `memory`, and `pids` to `user@1000.service`. Verify through `cgroup.controllers`.

To reproduce the broken-delegation test, remove `cpu` from `delegate.conf`, reboot, and launch `--cpus 1` containers in configurations D and E.

### Switching Docker modes

`switch-docker.sh` toggles `/etc/docker/daemon.json` (rootful vs. `userns-remap`) and restarts the daemon.

## 6. Benchmark image and tools

All workloads run inside one custom image, `csl-bench`, based on `debian:bookworm-slim`.

| Tool       | Version  | Use                                                        |
|------------|----------|------------------------------------------------------------|
| stress-ng  | 0.15.06  | CPU, memory, and process-creation pressure                 |
| sysbench   | 1.0.20   | `cpu` victim workload and `threads` scheduling throughput  |
| procps     | distro   | Process inspection                                         |
| uid_bench  | custom C | Nanosecond-scale syscall timing                            |

Analysis uses Python with pandas, scipy, and matplotlib. Resource counters are read directly from cgroups v2 files (`cpu.stat`, `memory.events`, `pids.current`, `pids.max`, `pids.events`).

### uid_bench

Compiled with `gcc`, using `clock_gettime(CLOCK_MONOTONIC)` over tight loops of:

- `getuid()`
- `stat()`
- `chown()` with `uid=0, gid=0`, on a file created inside the container
- `open(O_CREAT)` + `close` + `unlink`, on a world-writable (0777) host `/tmp` bind mount

A compiled program is used instead of a shell loop, because a bash `stat` loop spent almost all its time on fork and exec.

## 7. Experiments and parameters

| Experiment                  | Parameters                                                                                   | Runs                     |
|-----------------------------|----------------------------------------------------------------------------------------------|--------------------------|
| Host-root file read         | Host file `root:root`, mode 0600, bind-mounted read-only, read as container UID 0           | n = 1                    |
| Explicit limits             | `--cpus 1 --memory 256m --pids-limit 100`; stress-ng and a bash fork bomb                    | n = 1                    |
| Stress durations            | A-E: 30 s; F, G, H: 10 s CPU and 15 s memory                                                 | n = 1                    |
| Broken CPU delegation       | `cpu` removed from `delegate.conf`, then `--cpus 1` on D and E                               | n = 1                    |
| Uncapped fork bomb          | `--pids-limit` omitted, 100 ms process sampling, on A, D, E, F                                | n = 1                    |
| Co-located victim           | sysbench `cpu` victim (10 s) alone and with a stress-ng attacker (`--cpus 3 --memory 512m --pids-limit 200`) | 30 rounds   |
| Syscall latency             | `uid_bench` on all eight configurations                                                      | 30 rounds                |
| Multithreaded throughput    | sysbench `threads`, 4 threads, 10 s                                                          | 30 rounds                |
| Cgroup-depth ablation       | Rootful Docker moved to depth 5 via `--cgroup-parent`; seccomp/AppArmor disabled (`A_nosec`, `E_nosec`, `D_nosec`) | 30 rounds |

## 8. Measurement protocol

- **R1, configuration verification:** `/proc/self/uid_map`, `CapEff`, seccomp mode, AppArmor profile, cgroup depth, and storage driver are logged for each configuration.
- **R2, delegation verification:** systemd delegation of `cpuset`, `cpu`, `io`, `memory`, and `pids` is verified.
- **R3, confounder control:** `--network=none`, native overlay storage, and filesystem microbenchmarks on a shared host bind mount.
- **R4, statistics:** one warmup run is discarded, then 30 rotated, interleaved rounds run across configurations to cancel temporal drift. Reported: mean, median, SD, CV, and two-sided Mann-Whitney U p-values (alpha = 0.05) with Holm-Bonferroni correction against baseline A.

### Metric selection

Pilot tests kept only metrics that were sensitive to the mechanism, repeatable (target CV below 5%), and discriminative. Dropped metrics:

- a bash `stat` loop (replaced by `uid_bench`),
- `fio` random read/write (reads and writes bypass UID translation after open),
- saturated `nr_throttled` counts, coarse host `ls /` timing, and 1-minute load averages (replaced by CPU limit accuracy, `usage_usec` relative to the cap),
- sysbench p95 latency (0.01 ms resolution produced artificial swings; throughput in events per second is used instead).

## 9. Known testbed limitations

- Experiments ran in a VirtualBox guest on a hybrid P-core/E-core host, not on bare metal. Host scheduling jitter raised the mean CV in configurations F and G on `sysbench threads`, although medians and rank-based tests remained stable.
- Engine versions and internals differ across stacks (Docker v29.10.0 / runc 1.5.3 vs. Podman v3.4.4 / crun 0.17).
- The cgroup-depth ablation ran in a separate session, so its baseline (about 103k events) is lower than the main multithreaded figure (about 132k). Ablation variants are compared only against their own interleaved baseline.
- Kernel 5.15 (CFS) predates EEVDF kernels, and Ubuntu 22.04.5 predates the Ubuntu 24.04 AppArmor restrictions on unprivileged user namespaces.
- The security test covers a single host-root DAC file boundary, not a full capability-gated operations matrix, `--user 65534`, or runtime escape CVEs.

## 10. Reproduction checklist

- [ ] Ubuntu 22.04.5 VM with 4 vCPUs, 8 GB RAM, and a 25 GB ext4 disk
- [ ] Docker v29.10.0 and Podman v3.4.4 installed, rootful and rootless
- [ ] Subordinate ID ranges configured in `/etc/subuid` and `/etc/subgid`
- [ ] `delegate.conf` installed and verified through `cgroup.controllers`
- [ ] `csl-bench` image built and `uid_bench` compiled
- [ ] Per-configuration verification (R1) logged before each benchmark
- [ ] VM snapshot taken before stress and failure-mode tests