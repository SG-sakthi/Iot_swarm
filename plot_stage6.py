#!/usr/bin/env python3
"""Generate Stage 6 plots directly from Stage 5 output files."""

from __future__ import annotations

import re
import sys
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parent
venv_site = ROOT / ".venv/lib/python3.14/site-packages"
if venv_site.is_dir():
    sys.path.insert(0, str(venv_site))
try:
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
except ImportError as exc:
    raise SystemExit("ERROR: matplotlib is required. Install it with: python3 -m pip install matplotlib") from exc

TRACE_PATH = ROOT / "stage5_energy_resilience.tr"
METRICS_PATH = ROOT / "stage5_energy_metrics.log"
RESULTS = ROOT / "results"
PAIR_RE = re.compile(r"(\w+)=([^\s]+)")


def parse_trace():
    sends = {}
    receives = {}
    with TRACE_PATH.open(encoding="utf-8", errors="replace") as handle:
        for line in handle:
            fields = line.split()
            if len(fields) < 8 or fields[0] not in {"s", "r"} or fields[3] != "AGT" or fields[6] != "cbr":
                continue
            try:
                sequence = fields[5]
                item = (float(fields[1]), int(fields[7]))
                node = int(fields[2].strip("_"))
            except (ValueError, IndexError):
                continue
            if fields[0] == "s" and node == 0:
                sends.setdefault(sequence, item)
            elif fields[0] == "r" and node == 4:
                receives.setdefault(sequence, item)
    matched = sorted(
        ((sends[key][0], receives[key][0], receives[key][1]) for key in sends.keys() & receives.keys()),
        key=lambda record: record[1],
    )
    return sends, receives, matched


def parse_metrics():
    energy = defaultdict(list)
    elections = []
    changes = []
    with METRICS_PATH.open(encoding="utf-8", errors="replace") as handle:
        for line in handle:
            event = line.split(maxsplit=1)[0] if line.strip() else ""
            values = dict(PAIR_RE.findall(line))
            try:
                time = float(values["time"])
            except (KeyError, ValueError):
                continue
            if event == "ENERGY_UPDATE":
                try:
                    energy[int(values["node"])].append((time, float(values["energy"])))
                except (KeyError, ValueError):
                    continue
            elif event == "SWARM_ELECTION":
                try:
                    elections.append((time, int(values["leader"])))
                except (KeyError, ValueError):
                    continue
            elif event == "SWARM_LEADER_CHANGE":
                try:
                    changes.append((time, int(values["old"]), int(values["new"])))
                except (KeyError, ValueError):
                    continue
    return energy, elections, changes


def save(fig, name):
    fig.subplots_adjust(left=0.12, right=0.98, bottom=0.12, top=0.88)
    fig.savefig(RESULTS / name, dpi=160)
    plt.close(fig)


def main():
    missing = [str(path) for path in (TRACE_PATH, METRICS_PATH) if not path.is_file()]
    if missing:
        raise SystemExit("ERROR: required input file(s) missing: " + ", ".join(missing))
    RESULTS.mkdir(exist_ok=True)
    sends, receives, matched = parse_trace()
    energy, elections, changes = parse_metrics()

    fig, ax = plt.subplots(figsize=(7, 4.5))
    bars = ax.bar(["Sent", "Received"], [len(sends), len(receives)], color=["#247ba0", "#70c1b3"])
    pdr = len(receives) / len(sends) * 100 if sends else 0
    ax.set_title(f"Stage 5 Application Packet Delivery (PDR: {pdr:.2f}%)")
    ax.set_ylabel("Unique AGT CBR packets")
    ax.bar_label(bars, fmt="%d")
    save(fig, "stage6_pdr.png")

    fig, ax = plt.subplots(figsize=(7, 4.5))
    if matched:
        times = [receive for _, receive, _ in matched]
        ax.plot(times, range(1, len(times) + 1), color="#f28e2b", linewidth=2, label="Cumulative received packets")
        ax.set_xlabel("Simulation time (seconds)")
        ax.set_ylabel("Cumulative received packets")
        ax.legend()
    else:
        ax.text(0.5, 0.5, "No matched AGT CBR packets", ha="center", va="center")
    ax.set_title("Stage 5 Application Throughput Over Time")
    save(fig, "stage6_throughput.png")

    fig, ax = plt.subplots(figsize=(7, 4.5))
    for node in sorted(energy):
        times, values = zip(*energy[node])
        ax.plot(times, values, linewidth=2, label=f"Node {node}")
    ax.set_title("Stage 5 Energy Over Time")
    ax.set_xlabel("Simulation time (seconds)")
    ax.set_ylabel("Remaining energy (energy-units)")
    ax.legend(ncol=2)
    save(fig, "stage6_energy.png")

    fig, ax = plt.subplots(figsize=(8, 4.5))
    if elections:
        times = [time for time, _ in elections]
        leaders = [leader for _, leader in elections]
        ax.step(times, leaders, where="post", color="#59a14f", linewidth=2, label="Elected leader")
        for time, old, new in changes:
            ax.axvline(time, color="#e15759", alpha=0.65, linestyle="--")
            ax.annotate(f"{old}->{new}", (time, new), xytext=(4, 8), textcoords="offset points", fontsize=8)
        ax.set_xlabel("Simulation time (seconds)")
        ax.set_ylabel("Leader node ID")
        ax.set_yticks(sorted(set(leaders)))
        ax.legend()
    else:
        ax.text(0.5, 0.5, "No elections recorded", ha="center", va="center")
    ax.set_title("Stage 5 Swarm Leader Timeline")
    save(fig, "stage6_leader_events.png")
    print("Generated: results/stage6_pdr.png, results/stage6_throughput.png, results/stage6_energy.png, results/stage6_leader_events.png")


if __name__ == "__main__":
    main()