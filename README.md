# Rootless Containers and Cgroups v2: Mitigating Privilege Escalation and Resource Exhaustion

Experimental testbed, configuration files, benchmark scripts, raw datasets, and analysis code for the paper:

> **Rootless Containers and Cgroups v2: Mitigating Privilege Escalation and Resource Exhaustion**  
> Carlos Pereira, Guilherme Rodrigues, David Abreu  
> *University of Coimbra — CISUC/LASI, Department of Informatics Engineering (DEI)*

---

## 1. Overview

This repository provides a reproducible artifact evaluating eight symmetric container configurations across **Docker** and **Podman** on a pure **cgroups v2** unified hierarchy. Each pairwise comparison isolates a single kernel mechanism—Linux capability dropping, kernel UID/GID translation via user namespaces, full rootless execution (`user.slice` cgroup depth, systemd delegation, and AppArmor confinement), and container engine/runtime architecture (`runc` vs. `crun`)—while eliminating networking (`--network=none`) and userspace storage (`fuse-overlayfs`) confounders.

The artifact covers:
1. **Host-root DAC boundary verification** (container UID 0 reading a `0600 root:root` bind-mounted host file).
2. **Cgroups v2 resource-limit enforcement and failure modes** (explicit CPU/memory/PID caps, broken systemd `cpu` delegation, and uncapped fork-bomb ceilings).
3. **Co-located noisy-neighbor interference** (30 rotated, interleaved rounds).
4. **Nanosecond-scale syscall latency and AppArmor ablation** (30 rotated, interleaved rounds via a custom compiled C microbenchmark).
5. **Multithreaded scheduling throughput and cgroup-depth vs. seccomp/AppArmor ablation** (30 rotated, interleaved rounds).

---

## 2. Repository Structure

```text
CSLab_Workshop/
├── README.md                              # Documentation, script reference, and reproduction guide
├── .gitignore                             # Excludes compiled binaries (uid_bench) and Python caches
├── configs/                               # Testbed & container engine configuration files (Section IV)
│   ├── Dockerfile.bench                   # Builds the unified csl-bench image (stress-ng, sysbench, procps)
│   ├── delegate.conf                      # Systemd user@.service.d drop-in for cgroups v2 delegation
│   ├── daemon_userns_remap.json           # Docker daemon.json template for Config C (userns-remap)
│   └── switch-docker.sh                   # Toggles Docker between standard rootful (A, B) and userns-remap (C)
├── scripts/                               # Benchmark, verification, and failure-mode scripts (Sections III & V)
│   ├── uid_bench.c                        # Compiled C microbenchmark for nanosecond-scale syscall timing
│   ├── run_exp1_security.sh               # Exp 1: Host-root 0600 DAC boundary test (A–H, D_h, E_h)
│   ├── run_exp2_uidbench_30.sh            # Exp 2: 30-round interleaved syscall latency (A–H)
│   ├── run_exp2b_apparmor.sh              # Exp 2b: 30-round AppArmor ablation on Config A (A vs. A_unconf)
│   ├── run_exp3a_threads_30.sh            # Exp 3a: 30-round sysbench threads throughput (A–H)
│   ├── run_exp3b_ablation_30.sh           # Exp 3b: 30-round cgroup-depth vs. seccomp/AppArmor ablation
│   ├── run_exp4_victim_30.sh              # Exp 4: 30-round co-located victim impact (A–H)
│   ├── run_pilot_a.sh                     # Exp 5 (A–E): Explicit CPU, memory, and PID limit enforcement
│   ├── run_exp5_podman_limits.sh          # Exp 5 (F–H): Explicit CPU, memory, and PID limit enforcement
│   └── c2_diagnose_ADE.sh                 # Exp 5 (Failures): Uncapped fork-bomb ceiling sampler (A, D, E, F)
├── results/                               # Raw logs and 30-round CSVs backing all paper tables/figures
│   ├── 00_verify/
│   │   ├── env_specs.txt                  # Kernel, OS, VM resources, tool versions, and /etc/subuid|subgid
│   │   └── config_matrix_AH.txt           # Verified uid_map, CapEff, seccomp, AppArmor, and cgroup depth
│   ├── exp2_uidbench_30.csv               # Raw 30-round syscall latencies (A–H)
│   ├── exp2b_apparmor_30.csv              # Raw 30-round AppArmor ablation latencies (A vs. A_unconf)
│   ├── exp3a_threads_30.csv               # Raw 30-round multithreaded throughput (A–H)
│   ├── exp3b_ablation_30.csv              # Raw 30-round depth vs. seccomp/AppArmor ablation
│   ├── exp4_victim_30.csv                 # Raw 30-round co-located victim throughput (A–H)
│   └── exp5_limits_failures/              # Explicit limit logs (A–H), broken delegation, and fork-bomb logs
├── analysis/                              # Statistical analysis (Mann-Whitney U, Holm-Bonferroni, 95% CIs)
│   └── figures/                           # Generated publication figures (fig1, fig2, fig3 PDFs)
└── pilots/                                # Archived preliminary reconnaissance (Nov 18, not used in final paper)
    ├── 18_11.md
    └── testes_18_11.md
```

---

## 3. Testbed Specifications

All final paper experiments were executed on the following controlled environment (logged verbatim in `results/00_verify/env_specs.txt`):

| Component | Specification |
|---|---|
| **Host Machine** | 12th Gen Intel Core i7-12700H (hybrid P/E cores), 16 GB RAM, NVMe SSD |
| **Virtualization** | Oracle VM VirtualBox (4 vCPUs, 8 GB RAM / 7.8 GiB usable, 25 GB `ext4` virtual disk) |
| **Guest OS & Kernel** | Ubuntu 22.04.5 LTS (Jammy Jellyfish), Linux `5.15.0-203-generic` |
| **Cgroups Hierarchy** | Pure unified cgroups v2 (`cgroup2fs`), delegated controllers: `cpuset cpu io memory pids` |
| **Docker Stack** | Docker v29.10.0 (`runc` 1.5.3), rootful & rootless modes, native kernel overlay (`overlayfs`/`overlay2`) |
| **Podman Stack** | Podman v3.4.4 (`crun` 0.17), rootful & rootless modes, native kernel overlay (`overlay`) |
| **Benchmark Image** | Custom `csl-bench` (`debian:bookworm-slim` + `stress-ng` v0.15.06, `sysbench` v1.0.20, `procps`) |
| **Subordinate IDs** | `user:100000:65536` (D, E), `dockremap:200000:65536` (C), `containers:300000:262144` (H) |

---

## 4. Evaluated Configurations (A–H)

Default seccomp filtering (mode 2) is active across all eight configurations. For the host-root DAC boundary test (Exp 1), hardened rootless variants (`D_h`, `E_h`) additionally apply `--cap-drop=ALL`.

| ID | Engine & Mode | Key Setting | Cgroup Depth | AppArmor | Isolated Variable |
|---|---|---|---|---|---|
| **A** | Rootful Docker | Default capabilities (14 caps, `a80425fb`) | 2 (`system.slice`) | Enforced | Docker baseline |
| **B** | Rootful Docker | `--cap-drop=ALL` (`00000000`) | 2 (`system.slice`) | Enforced | Capability hardening (Docker) |
| **C** | Rootful Docker | `userns-remap` (`0->200000`) | 2 (`system.slice`) | Enforced | UID/GID translation only (Docker) |
| **D** | Rootless Podman | Default rootless (`0->1000, 1->100000`, 11 caps) | 6 (`user.slice`) | Unconfined | Daemonless rootless (`crun`) |
| **E** | Rootless Docker | Default rootless (`0->1000, 1->100000`, 14 caps) | 5 (`user.slice`) | Unconfined | Rootless daemon (`runc`) |
| **F** | Rootful Podman | Default capabilities (11 caps, `800405fb`) | 3 (`machine.slice`) | Enforced | Podman baseline |
| **G** | Rootful Podman | `--cap-drop=ALL` (`00000000`) | 3 (`machine.slice`) | Enforced | Capability hardening (Podman) |
| **H** | Rootful Podman | `--userns=auto` (`0->300000`) | 3 (`machine.slice`) | Enforced | UID/GID translation only (Podman) |

---

## 5. Paper-to-Artifact Traceability

| Paper Element | Description | Backing Script(s) | Raw Data / Output File(s) |
|---|---|---|---|
| **Section IV** | Hardware, OS, kernel, versions, subuid/subgid | `configs/*` | `results/00_verify/env_specs.txt` |
| **Table II** | Verified settings & host-root DAC boundary | `scripts/run_exp1_security.sh` | `results/00_verify/config_matrix_AH.txt` |
| **Section V-B** | Explicit CPU/memory/PID limit enforcement | `scripts/run_pilot_a.sh`, `scripts/run_exp5_podman_limits.sh` | `results/exp5_limits_failures/config_{A..E}.txt`, `exp5_limits_FGH.txt` |
| **Table III** | Broken `cpu` delegation & uncapped fork bombs | `scripts/c2_diagnose_ADE.sh` | `results/exp5_limits_failures/c1_broken_delegation.txt`, `c2_diagnose_ADE.txt`, `c2_limits_audit.txt` |
| **Fig. 1** | Co-located victim throughput (30 rounds) | `scripts/run_exp4_victim_30.sh` | `results/exp4_victim_30.csv`, `analysis/figures/fig1_victim_impact.pdf` |
| **Table IV & Fig. 2** | Syscall latency via `uid_bench` (30 rounds) | `scripts/uid_bench.c`, `scripts/run_exp2_uidbench_30.sh` | `results/exp2_uidbench_30.csv`, `analysis/figures/fig2_uidbench.pdf` |
| **Section V-D (AppArmor)** | AppArmor ablation (`A` vs. `A_unconf`, 30 rounds) | `scripts/run_exp2b_apparmor.sh` | `results/exp2b_apparmor_30.csv` |
| **Fig. 3a & 3b** | Multithreaded throughput & depth ablation (30 rounds) | `scripts/run_exp3a_threads_30.sh`, `scripts/run_exp3b_ablation_30.sh` | `results/exp3a_threads_30.csv`, `results/exp3b_ablation_30.csv`, `analysis/figures/fig3_threads_ablation.pdf` |

---

## 6. Detailed Script and Configuration Reference

### Configuration Files (`configs/`)

* **`Dockerfile.bench`**  
  Defines the single container image (`csl-bench`) shared across all eight configurations. Built on `debian:bookworm-slim`, it installs `stress-ng`, `sysbench`, and `procps` so every engine executes identical userspace binaries.
* **`delegate.conf`**  
  Systemd drop-in file placed at `/etc/systemd/system/user@.service.d/delegate.conf` containing `Delegate=cpu cpuset io memory pids`. Without this file, systemd does not delegate `cpu`, `cpuset`, or `io` controllers to unprivileged user sessions (`user@1000.service`), causing rootless resource limits to fail closed.
* **`daemon_userns_remap.json`**  
  Docker daemon configuration (`{"userns-remap": "default"}`) used to enable host-UID remapping onto the `dockremap` subordinate ID range (`200000:65536`) for Configuration **C**.
* **`switch-docker.sh`**  
  Helper script that cleanly toggles rootful Docker between standard mode (Configurations **A** and **B**, no `userns-remap`) and remapped mode (Configuration **C**, copying `daemon_userns_remap.json` to `/etc/docker/daemon.json`), restarts `docker.service`, and waits for the daemon socket to become ready. This guarantees that standard and remapped Docker never interfere with each other.

### Benchmark & Security Scripts (`scripts/`)

* **`uid_bench.c`**  
  Custom C microbenchmark compiled with `gcc -O2` to eliminate shell `fork+exec` overhead and measure nanosecond-scale syscall latency using `clock_gettime(CLOCK_MONOTONIC)`. It executes tight loops of four operations on a world-writable (`0777`) host `/tmp` bind mount (`/data`):
  1. `getuid()` — pure credential read in kernel space (zero VFS interaction).
  2. `stat()` — path-based VFS metadata lookup traversing AppArmor LSM hooks and UID/GID translation.
  3. `chown(path, 0, 0)` — metadata modification triggering credential mapping and VFS/LSM checks.
  4. `open(O_CREAT) + close() + unlink()` — full file creation and deletion lifecycle.
  Outputs a single CSV line (`getuid_ns,stat_ns,chown_ns,create_unlink_ns`) per container invocation.

* **`run_exp1_security.sh`** *(Exp 1 — Host-Root DAC Boundary)*  
  Creates a host file owned by `root:root` with strict permissions (`0600`), bind-mounts it read-only into each container (`A`–`H` plus hardened rootless `D_h` and `E_h` with `--cap-drop=ALL`), and attempts to read it as container UID 0. Logs `/proc/self/uid_map`, `CapEff`, `Seccomp`, AppArmor profile, cgroup path/depth, and whether the read succeeded (`Allow`) or failed with `Permission denied` (`Block`).

* **`run_exp2_uidbench_30.sh`** *(Exp 2 — Syscall Latency Across A–H)*  
  Runs 1 discarded warm-up round followed by **30 rotated, interleaved rounds** of `uid_bench` across all eight configurations (`A`–`H`). Each container runs with `--network=none`, bind-mounting the compiled `uid_bench` binary read-only and a clean `/tmp/exp2_benchdir` directory (`0777`). Rotating configuration order across rounds cancels temporal host jitter and thermal drift. Writes raw nanosecond latencies to `results/exp2_uidbench_30.csv`.

* **`run_exp2b_apparmor.sh`** *(Exp 2b — Direct AppArmor Ablation on Syscalls)*  
  Isolates the effect of AppArmor LSM hooks on VFS syscalls without changing container engine, user namespace, or cgroup depth. Runs 1 warm-up + **30 alternating rounds** comparing default rootful Docker (**A**, `docker-default` AppArmor enforced) against rootful Docker with `--security-opt apparmor=unconfined` (`A_unconf`). Writes raw outputs to `results/exp2b_apparmor_30.csv` and computes mean latencies, CV, 95% bootstrap CIs, and Mann-Whitney U $p$-values.

* **`run_exp3a_threads_30.sh`** *(Exp 3a — Multithreaded Scheduling Throughput)*  
  Measures CFS hierarchical scheduling overhead under high thread contention using `sysbench threads --threads=4 --time=10 run` across all eight configurations (`A`–`H`) with `--network=none`. Executes 1 warm-up + **30 rotated, interleaved rounds** and records total events per run in `results/exp3a_threads_30.csv`.

* **`run_exp3b_ablation_30.sh`** *(Exp 3b — Cgroup Depth vs. Seccomp/AppArmor Ablation)*  
  Separates cgroup hierarchy depth from security-profile overhead on `sysbench threads` (4 threads, 10 s). Runs 1 warm-up + **30 interleaved rounds** across seven variants: `A_base` (depth 2), `A_nosec` (depth 2, seccomp & AppArmor unconfined), `F_base` (Podman depth 3), `A_deep5` (rootful Docker forced to depth 5 via `--cgroup-parent` with a nested systemd slice), `E_base` (rootless Docker depth 5), `E_nosec` (rootless Docker, seccomp unconfined), and `D_nosec` (rootless Podman, seccomp unconfined). Writes raw event counts to `results/exp3b_ablation_30.csv`.

* **`run_exp4_victim_30.sh`** *(Exp 4 — Co-located Noisy-Neighbor Interference)*  
  Evaluates cgroups v2 isolation under contention across all eight configurations (`A`–`H`). In each of **30 rotated, interleaved rounds** (after 1 warm-up), it measures a single-threaded `sysbench cpu` victim (10 s) first alone (baseline) and then concurrently alongside a capped `stress-ng` attacker (`--cpus 3 --memory 512m --pids-limit 200`). Records baseline throughput, under-attack throughput, and percentage degradation in `results/exp4_victim_30.csv`.

* **`run_pilot_a.sh` & `run_exp5_podman_limits.sh`** *(Exp 5 — Explicit Resource-Limit Enforcement)*  
  Single-run ($n=1$) functional verifications of cgroups v2 enforcement under `--cpus 1 --memory 256m --pids-limit 100` for Docker/rootless configurations `A`–`E` (`run_pilot_a.sh`, 30 s stress runs) and rootful Podman configurations `F`–`H` (`run_exp5_podman_limits.sh`, 10 s CPU / 15 s memory runs). Reads per-container cgroups v2 pseudo-files directly (`cpu.stat` `usage_usec`, `memory.events` `oom_kill`, `pids.current`, `pids.max`, and `pids.events` `max`) to verify CPU throttling accuracy, in-cgroup OOM containment, and hard fork-bomb capping at 100/100 PIDs.

* **`c2_diagnose_ADE.sh`** *(Exp 5 — Uncapped Fork-Bomb Ceilings)*  
  Launches a standard bash fork bomb (`:(){ :|:& };:`) with `--pids-limit` omitted across rootful Docker (**A**), rootless Podman (**D**), rootless Docker (**E**), and rootful Podman (**F**), sampling host task counts every 100 ms until plateau, then cleaning up the container and confirming host recovery. Exposes systemd's `DefaultTasksMax=9384` ceiling on Docker versus Podman's built-in 2,048 PID default.

---

## 7. Step-by-Step Reproduction Guide

### Step 1: Verify Pure Cgroups v2 on the Guest VM
Ensure the guest runs Ubuntu 22.04.5 LTS with a pure unified cgroups v2 hierarchy:
```bash
stat -fc %T /sys/fs/cgroup/
# Expected output: cgroup2fs

cat /sys/fs/cgroup/cgroup.controllers
# Expected: cpuset cpu io memory hugetlb pids rdma misc
```

### Step 2: Configure Subordinate ID Ranges and Systemd Delegation
1. Configure non-overlapping `/etc/subuid` and `/etc/subgid` ranges (replace `user` with your unprivileged username if different):
   ```bash
   sudo tee /etc/subuid /etc/subgid >/dev/null <<'EOF'
   user:100000:65536
   dockremap:200000:65536
   containers:300000:262144
   EOF
   ```
2. Install the systemd cgroups v2 delegation drop-in and reload:
   ```bash
   sudo mkdir -p /etc/systemd/system/user@.service.d
   sudo cp configs/delegate.conf /etc/systemd/system/user@.service.d/delegate.conf
   sudo systemctl daemon-reload
   # Log out and back in (or reboot), then verify:
   cat /sys/fs/cgroup/user.slice/user-$(id -u).slice/user@$(id -u).service/cgroup.controllers
   # Expected: cpuset cpu io memory pids
   ```

### Step 3: Build the Unified `csl-bench` Image and Compile `uid_bench`
Build `csl-bench` in every container store used by the eight configurations so no runtime pulls images during benchmarking:
```bash
# 1. Rootful Docker (Configs A & B)
./configs/switch-docker.sh ab
sudo docker build -t csl-bench -f configs/Dockerfile.bench configs/

# 2. Rootful Docker with userns-remap (Config C)
./configs/switch-docker.sh c
sudo docker build -t csl-bench -f configs/Dockerfile.bench configs/
./configs/switch-docker.sh ab

# 3. Rootless Docker (Config E)
DOCKER_HOST="unix:///run/user/$(id -u)/docker.sock" docker build -t csl-bench -f configs/Dockerfile.bench configs/

# 4. Rootless Podman (Config D) and Rootful Podman (Configs F, G, H)
podman build -t csl-bench -f configs/Dockerfile.bench configs/
sudo podman build -t csl-bench -f configs/Dockerfile.bench configs/

# 5. Compile the C syscall microbenchmark
gcc -O2 -Wall -o scripts/uid_bench scripts/uid_bench.c
```

### Step 4: Execute the Experiments
> **Note:** Before running scripts, inspect path variables at the top of each `.sh` file (`BIN`, `OUT`, `switch-docker.sh` path) and adjust them to match your local clone directory if needed. Take a VirtualBox snapshot before running the stress and failure-mode tests (Exp 5).

```bash
# Exp 1: Host-root 0600 DAC boundary verification (Table II)
bash scripts/run_exp1_security.sh

# Exp 2: 30-round syscall latency across A–H (Table IV & Fig. 2)
bash scripts/run_exp2_uidbench_30.sh

# Exp 2b: 30-round AppArmor ablation on Config A (Section V-D)
bash scripts/run_exp2b_apparmor.sh

# Exp 3a: 30-round multithreaded throughput across A–H (Fig. 3a)
bash scripts/run_exp3a_threads_30.sh

# Exp 3b: 30-round cgroup-depth vs. seccomp/AppArmor ablation (Fig. 3b)
bash scripts/run_exp3b_ablation_30.sh

# Exp 4: 30-round co-located victim impact across A–H (Fig. 1)
bash scripts/run_exp4_victim_30.sh

# Exp 5: Explicit limits (A–H) and uncapped fork-bomb ceilings (Table III)
bash scripts/run_pilot_a.sh
bash scripts/run_exp5_podman_limits.sh
bash scripts/c2_diagnose_ADE.sh
```

**Reproducing Broken `cpu` Delegation (Table III):**
1. Remove `cpu` from `/etc/systemd/system/user@.service.d/delegate.conf`, reload systemd, and reboot.
2. Attempt to start a `--cpus 1` container in Rootless Podman (**D**) and Rootless Docker (**E**). Both engines fail closed (Podman prints `cgroup controller 'cpu' is not available`; Rootless Docker reports a misleading CFS kernel-support message).
3. Restore `configs/delegate.conf` and reboot.

### Step 5: Reproduce Statistical Analysis and Figures
Install the required Python packages (`pandas`, `numpy`, `scipy`, `matplotlib`) and run the analysis script(s) in `analysis/` against the raw CSVs in `results/`:
```bash
pip install pandas numpy scipy matplotlib
python3 analysis/<analysis_script>.py
```
This reproduces the summary statistics (mean, median, SD, CV), two-sided Mann-Whitney U $p$-values, Holm-Bonferroni corrections, 95% bootstrap confidence intervals (10,000 resamples), and the publication figures in `analysis/figures/`.

---

## 8. Key Findings Summary

* **Host-Root DAC Boundary:** Dropping all Linux capabilities in rootful containers (**B**, **G**, `CapEff = 0`) still allowed reading a `0600 root:root` host file because host UID 0 satisfies standard Linux file-owner checks without capabilities. Every user-namespace configuration (**C**, **H**, **D**, `D_h`, **E**, `E_h`) blocked access with `Permission denied`.
* **Negligible UID/GID Translation Overhead:** Comparing remapped rootful containers against rootful baselines (**A** vs. **C**; **F** vs. **H**) showed no statistically significant cost: path-based syscalls stayed within 1.0% ($p \ge 0.34$, 95% CIs within $\pm 3.0\%$) and multithreaded Docker throughput stayed within 0.4% ($p = 0.620$, 95% CI $[-1.44\%, +0.65\%]$).
* **Cgroup Depth Drives Multithreaded Slowdown:** Rootless Docker (**E**, depth 5) and Rootless Podman (**D**, depth 6) incurred 11.1% and 14.1% slowdowns on `sysbench threads`. Forcing rootful Docker to depth 5 (`A_deep5`) reproduced the penalty ($-11.63\%$ vs. `E_base` $-10.72\%$), confirming CFS hierarchical scheduling across deeper `user.slice` cgroups as the primary driver.
* **AppArmor Explains the Rootless Syscall Speedup:** Rootless **D** and **E** ran 42.8%–43.8% faster on `stat()` and 15.1%–17.4% faster on `chown()`. Running rootful **A** with `--security-opt apparmor=unconfined` reproduced this gap ($-40.28\%$ / $-279.7\text{ ns}$ on `stat()`, $-15.83\%$ on `chown()`, $p = 3.02 \times 10^{-11}$; `getuid()` unchanged at $+0.32\%$, $p = 0.404$), directly confirming AppArmor LSM hook overhead.
* **Cgroups v2 Isolation & Failure Modes:** Once delegated, all eight configurations enforced explicit CPU, memory, and PID caps and showed comparable co-located victim degradation ($-16.23\%$ to $-18.07\%$, no significant difference from **A** after Holm-Bonferroni correction). Both rootless engines failed closed on missing `cpu` delegation, and Podman enforced a 4.6x tighter default fork-bomb ceiling than Docker (2,048 vs. 9,384 tasks).

---

## 9. Note on Archived Preliminary Pilots (`pilots/`)

The `pilots/` directory (`18_11.md` and `testes_18_11.md`) preserves our initial reconnaissance from November 18 conducted on an earlier, smaller VM (Ubuntu 26.04.1 LTS, Kernel 7.0.0-43-generic, 1 vCPU, 2 GB RAM, comparing only rootless Podman 5.7.0 against rootful Docker 29.1.3). **None of the measurements in `pilots/` are used in the final paper.** They are retained solely for methodological transparency because the limitations identified in that early run—confounding engine with rootless mode, single-run variance, zero `bogo ops` on memory stress, incomplete PID logs, and reading root cgroup counters instead of per-container cgroups—directly motivated the final eight-configuration, 30-round interleaved experimental protocol.

---

## 10. AI Utilization Disclosure

In accordance with academic integrity and workshop transparency guidelines, we disclose that generative AI assistants (large language models) were used as collaborative tools during the preparation of this project in the following bounded capacities:
* **Scripting and Automation:** Assisting in drafting, debugging, and refactoring shell benchmark, the C syscall microbenchmark (`scripts/uid_bench.c`), and Python statistical analysis/plotting scripts.
* **Documentation and Academic Editing:** Assisting with LaTeX formatting (`IEEEtran` tables and layout), improving grammar in the manuscript, and structuring this `README.md`.

All experimental design decisions, VirtualBox testbed configuration, container engine deployments, benchmark executions, raw data collection, failure-mode verifications, and scientific interpretations were performed, executed and independently verified by the authors on the testbed. No experimental data, measurements, or statistical results were generated or fabricated by AI.