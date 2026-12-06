import os
import pandas as pd
import numpy as np
from scipy.stats import mannwhitneyu
import matplotlib.pyplot as plt

BASE = os.path.expanduser("~/csl-research/final_runs")
FIG_DIR = os.path.join(BASE, "figures")
os.makedirs(FIG_DIR, exist_ok=True)

plt.rcParams.update({
    "font.size": 8,
    "axes.labelsize": 8,
    "axes.titlesize": 8.5,
    "xtick.labelsize": 7.5,
    "ytick.labelsize": 7.5,
    "legend.fontsize": 7,
    "figure.dpi": 300,
})

CFGS = ["A", "B", "C", "D", "E", "F", "G", "H"]

def mw_p(a, b):
    _, p = mannwhitneyu(a, b, alternative="two-sided")
    return p

# ---------------------------------------------------------
# 1. EXP 4: Co-located Victim Impact (Figure 1)
# ---------------------------------------------------------
df4 = pd.read_csv(os.path.join(BASE, "04_victim_impact/exp4_victim_30.csv"))
g4 = df4.groupby("config")
print("=== EXP 4: MANN-WHITNEY U (drop_pct vs A) ===")
for c in CFGS[1:]:
    p = mw_p(df4[df4.config == "A"]["drop_pct"], df4[df4.config == c]["drop_pct"])
    print(f"  A vs {c}: p = {p:.4g}")

x = np.arange(len(CFGS))
w = 0.36
base_m = [g4["base_eps"].mean()[c] for c in CFGS]
base_s = [g4["base_eps"].std()[c] for c in CFGS]
atk_m  = [g4["atk_eps"].mean()[c] for c in CFGS]
atk_s  = [g4["atk_eps"].std()[c] for c in CFGS]
drops  = [g4["drop_pct"].mean()[c] for c in CFGS]

fig, ax = plt.subplots(figsize=(3.5, 2.3))
ax.bar(x - w/2, base_m, w, yerr=base_s, capsize=2, label="Baseline", color="#4C72B0", edgecolor="black", linewidth=0.4)
ax.bar(x + w/2, atk_m,  w, yerr=atk_s,  capsize=2, label="Under Attack", color="#DD8452", edgecolor="black", linewidth=0.4)
for i, d in enumerate(drops):
    ax.text(x[i] + w/2, atk_m[i] + atk_s[i] + 55, f"{d:.1f}%", ha="center", va="bottom", fontsize=6)
ax.set_xticks(x)
ax.set_xticklabels(CFGS)
ax.set_ylabel("Victim Throughput (events/s)")
ax.set_xlabel("Configuration")
ax.set_ylim(0, 4200)
ax.legend(loc="lower right", frameon=True)
ax.grid(axis="y", linestyle="--", alpha=0.4)
fig.tight_layout()
fig.savefig(os.path.join(FIG_DIR, "fig1_victim_impact.pdf"))
fig.savefig(os.path.join(FIG_DIR, "fig1_victim_impact.png"))
plt.close(fig)

# ---------------------------------------------------------
# 2. EXP 2: Syscall Latency uid_bench (Figure 2)
# ---------------------------------------------------------
df2 = pd.read_csv(os.path.join(BASE, "02_uid_bench/exp2_uidbench_30.csv"))
print("\n=== EXP 2: MANN-WHITNEY U (stat_ns & chown_ns) ===")
for col in ["getuid_ns", "stat_ns", "chown_ns", "create_unlink_ns"]:
    p_ac = mw_p(df2[df2.config == "A"][col], df2[df2.config == "C"][col])
    p_fh = mw_p(df2[df2.config == "F"][col], df2[df2.config == "H"][col])
    p_ae = mw_p(df2[df2.config == "A"][col], df2[df2.config == "E"][col])
    print(f"  {col}: A vs C p={p_ac:.4g} | F vs H p={p_fh:.4g} | A vs E p={p_ae:.4g}")

fig, axes = plt.subplots(1, 2, figsize=(3.5, 2.1), sharey=False)
for ax, col, title in zip(axes, ["stat_ns", "chown_ns"], ["stat() Latency", "chown() Latency"]):
    g2 = df2.groupby("config")[col]
    means = [g2.mean()[c] for c in CFGS]
    stds  = [g2.std()[c] for c in CFGS]
    colors = ["#55A868" if c in ("D", "E") else "#4C72B0" for c in CFGS]
    ax.bar(x, means, yerr=stds, capsize=2, color=colors, edgecolor="black", linewidth=0.4)
    ax.set_xticks(x)
    ax.set_xticklabels(CFGS, fontsize=6.5)
    ax.set_title(title)
    ax.set_ylabel("Latency (ns/op)")
    ax.grid(axis="y", linestyle="--", alpha=0.4)
fig.tight_layout()
fig.savefig(os.path.join(FIG_DIR, "fig2_uidbench.pdf"))
fig.savefig(os.path.join(FIG_DIR, "fig2_uidbench.png"))
plt.close(fig)

# ---------------------------------------------------------
# 3. EXP 3a & 3b: Multithreaded Throughput & Ablation (Figure 3)
# ---------------------------------------------------------
df3a = pd.read_csv(os.path.join(BASE, "03_threads_ablation/exp3a_threads_30.csv"))
df3b = pd.read_csv(os.path.join(BASE, "03_threads_ablation/exp3b_ablation_30.csv"))

print("\n=== EXP 3a: MANN-WHITNEY U (total_events) ===")
for c1, c2 in [("A", "C"), ("F", "H"), ("A", "E"), ("A", "D"), ("A", "F")]:
    p = mw_p(df3a[df3a.config == c1]["total_events"], df3a[df3a.config == c2]["total_events"])
    print(f"  {c1} vs {c2}: p = {p:.4g}")

print("\n=== EXP 3b: MANN-WHITNEY U (ablation vs A_base) ===")
for v in ["A_deep5", "A_nosec", "E_base", "E_nosec", "D_nosec", "F_base"]:
    p = mw_p(df3b[df3b.variant == "A_base"]["total_events"], df3b[df3b.variant == v]["total_events"])
    print(f"  A_base vs {v}: p = {p:.4g}")

fig, (ax1, ax2) = plt.subplots(2, 1, figsize=(3.5, 3.8))

# Panel A: Exp 3a (A-H)
g3a = df3a.groupby("config")["total_events"]
m3a = [g3a.median()[c] / 1000.0 for c in CFGS]
s3a = [g3a.std()[c] / 1000.0 for c in CFGS]
c3a = ["#55A868" if c in ("D", "E") else ("#C44E52" if c in ("F", "G", "H") else "#4C72B0") for c in CFGS]
ax1.bar(x, m3a, yerr=s3a, capsize=2, color=c3a, edgecolor="black", linewidth=0.4)
ax1.set_xticks(x)
ax1.set_xticklabels(CFGS)
ax1.set_ylabel("Median Events (x1000)")
ax1.set_title("(a) Multithreaded Throughput Across Configs A-H")
ax1.set_ylim(0, 155)
ax1.grid(axis="y", linestyle="--", alpha=0.4)

# Panel B: Exp 3b (Ablation)
vars_order = ["A_base", "A_nosec", "F_base", "A_deep5", "E_base", "E_nosec", "D_nosec"]
labels_b   = ["A\n(d=2)", "A\nnosec", "F\n(d=3)", "A_deep5\n(d=5)", "E\n(d=5)", "E\nnosec", "D\nnosec"]
g3b = df3b.groupby("variant")["total_events"]
m3b = [g3b.median()[v] / 1000.0 for v in vars_order]
s3b = [g3b.std()[v] / 1000.0 for v in vars_order]
c3b = ["#4C72B0", "#4C72B0", "#C44E52", "#8172B3", "#55A868", "#55A868", "#55A868"]
xb = np.arange(len(vars_order))
ax2.bar(xb, m3b, yerr=s3b, capsize=2, color=c3b, edgecolor="black", linewidth=0.4)
ax2.set_xticks(xb)
ax2.set_xticklabels(labels_b, fontsize=6.5)
ax2.set_ylabel("Median Events (x1000)")
ax2.set_title("(b) Cgroup-Depth vs. Seccomp/AppArmor Ablation")
ax2.set_ylim(0, 130)
ax2.grid(axis="y", linestyle="--", alpha=0.4)

fig.tight_layout()
fig.savefig(os.path.join(FIG_DIR, "fig3_threads_ablation.pdf"))
fig.savefig(os.path.join(FIG_DIR, "fig3_threads_ablation.png"))
plt.close(fig)

print("\nSaved figures to:", FIG_DIR)
