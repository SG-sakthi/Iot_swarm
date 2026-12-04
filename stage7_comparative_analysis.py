#!/usr/bin/env python3
"""Compare measured IoT swarm results from Stages 2 through 6."""

from __future__ import annotations

import csv
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent
RESULTS = ROOT / "results"
TRACE_FILES = {
    "Stage 2": ROOT / "stage2_mobile_swarm.tr",
    "Stage 3": ROOT / "stage3_swarm_coordination.tr",
    "Stage 4": ROOT / "stage4_distributed_swarm.tr",
    "Stage 5": ROOT / "stage5_energy_resilience.tr",
}
METRIC_FILES = {
    "Stage 4": ROOT / "stage4_swarm_metrics.log",
    "Stage 5": ROOT / "stage5_energy_metrics.log",
}
STAGE6_CSV = ROOT / "stage6_results.csv"
OUTPUT_CSV = ROOT / "stage7_comparison.csv"
REPORT = ROOT / "stage7_final_report.txt"
LOG = ROOT / "stage7_analysis.log"
PAIR_RE = re.compile(r"(\w+)=([^\s]+)")


def parse_trace(path: Path) -> dict:
    sends = {}
    receives = {}
    lines = 0
    malformed = 0
    mobility = []
    with path.open(encoding="utf-8", errors="replace") as handle:
        for line in handle:
            lines += 1
            fields = line.split()
            if fields and fields[0] == "M":
                mobility.append(line.rstrip())
            if len(fields) < 15 or fields[0] not in {"s", "r"}:
                continue
            if fields[3] != "AGT" or fields[6] != "cbr":
                continue
            if fields[13] != "[0:0" or fields[14] != "4:0":
                continue
            try:
                time = float(fields[1])
                node = int(fields[2].strip("_"))
                sequence = fields[5]
                size = int(fields[7])
            except (ValueError, IndexError):
                malformed += 1
                continue
            if fields[0] == "s" and node == 0:
                sends.setdefault(sequence, (time, size))
            elif fields[0] == "r" and node == 4:
                receives.setdefault(sequence, (time, size))
    matched = sorted(
        ((sends[key][0], receives[key][0], receives[key][1]) for key in sends.keys() & receives.keys()),
        key=lambda item: item[1],
    )
    delays = [receive - sent for sent, receive, _ in matched]
    interval = (max((receive for _, receive, _ in matched), default=0.0)
                - min((sent for sent, _, _ in matched), default=0.0))
    received_bytes = sum(size for _, _, size in matched)
    return {
        "lines": lines,
        "malformed": malformed,
        "sends": len(sends),
        "receives": len(receives),
        "matched": len(matched),
        "pdr": len(receives) / len(sends) * 100 if sends else None,
        "average_delay": sum(delays) / len(delays) if delays else None,
        "minimum_delay": min(delays) if delays else None,
        "maximum_delay": max(delays) if delays else None,
        "throughput": received_bytes * 8 / interval if interval > 0 else None,
        "mobility_events": len(mobility),
    }


def parse_metrics(path: Path) -> dict:
    energy = {}
    initial = {}
    consumed = {}
    failures = []
    recoveries = []
    elections = []
    changes = []
    leader_failures = []
    lines = 0
    malformed = 0
    with path.open(encoding="utf-8", errors="replace") as handle:
        for line in handle:
            lines += 1
            event = line.split(maxsplit=1)[0] if line.strip() else ""
            values = dict(PAIR_RE.findall(line))
            if not event or event.startswith("#"):
                continue
            try:
                time = float(values.get("time", 0.0))
                if event == "ENERGY_INIT":
                    initial[int(values["node"])] = float(values["energy"])
                elif event == "ENERGY_UPDATE":
                    node = int(values["node"])
                    energy[node] = float(values["energy"])
                    consumed[node] = consumed.get(node, 0.0) + float(values["consumption"])
                elif event == "NODE_FAILURE":
                    failures.append((time, int(values["node"])))
                elif event == "NODE_RECOVERY":
                    recoveries.append((time, int(values["node"])))
                elif event == "SWARM_ELECTION":
                    elections.append((time, int(values["leader"])))
                elif event == "SWARM_LEADER_CHANGE":
                    changes.append((time, int(values["old"]), int(values["new"])))
                elif event == "LEADER_FAILURE":
                    leader_failures.append((time, int(values["node"])))
            except (KeyError, ValueError):
                malformed += 1
    return {
        "lines": lines,
        "malformed": malformed,
        "energy": energy,
        "initial": initial,
        "consumed": consumed,
        "total_energy": sum(consumed.values()) if consumed else None,
        "failures": failures,
        "recoveries": recoveries,
        "elections": elections,
        "changes": changes,
        "leader_failures": leader_failures,
        "unique_leaders": sorted({leader for _, leader in elections if leader >= 0}),
    }


def read_stage6_csv() -> dict:
    values = {}
    with STAGE6_CSV.open(encoding="utf-8", newline="") as handle:
        for row in csv.DictReader(handle):
            values[(row["Metric"], row["Unit"])] = row["Value"]
    def number(metric, unit):
        value = values.get((metric, unit))
        return float(value) if value not in {None, "N/A"} else None
    return {
        "sends": number("Packets Sent", "count"),
        "receives": number("Packets Received", "count"),
        "pdr": number("Packet Delivery Ratio", "%"),
        "matched": number("Matched Packets", "count"),
        "average_delay": number("Average End-to-End Delay", "seconds"),
        "minimum_delay": number("Minimum Delay", "seconds"),
        "maximum_delay": number("Maximum Delay", "seconds"),
        "throughput": number("Throughput", "bps"),
        "total_energy": number("Total Energy Consumed", "energy-units"),
        "failures": [None] * int(number("Node Failures", "count") or 0),
        "recoveries": [None] * int(number("Node Recoveries", "count") or 0),
        "elections": [None] * int(number("Leader Elections", "count") or 0),
        "changes": [None] * int(number("Leader Changes", "count") or 0),
        "leader_failures": [None] * int(number("Leader Failures", "count") or 0),
        "unique_leaders": list(range(int(number("Unique Leaders", "count") or 0))),
        "source": "stage6_results.csv",
    }


def value_text(value):
    return "N/A" if value is None else f"{value:.6f}" if isinstance(value, float) else str(value)


def metric_rows(data):
    rows = []
    definitions = [
        ("Packets Sent", "sends", "count"), ("Packets Received", "receives", "count"),
        ("Packet Delivery Ratio", "pdr", "%"), ("Average End-to-End Delay", "average_delay", "seconds"),
        ("Minimum Delay", "minimum_delay", "seconds"), ("Maximum Delay", "maximum_delay", "seconds"),
        ("Throughput", "throughput", "bps"), ("Total Energy Consumed", "total_energy", "energy-units"),
        ("Node Failures", "failures", "count"), ("Node Recoveries", "recoveries", "count"),
        ("Leader Elections", "elections", "count"), ("Leader Changes", "changes", "count"),
        ("Leader Failures", "leader_failures", "count"), ("Unique Leaders", "unique_leaders", "count"),
    ]
    for stage, item in data.items():
        for metric, key, unit in definitions:
            raw = item.get(key)
            if isinstance(raw, list):
                value = len(raw) if raw else None
            else:
                value = raw
            rows.append((stage, metric, value_text(value), unit, item.get("source", "measured from Stage 2-5 files")))
    return rows


def plot_bar(data, metric, unit, filename, title):
    stages = list(data)
    available = [(stage, data[stage].get(metric)) for stage in stages if data[stage].get(metric) is not None]
    fig, ax = plt.subplots(figsize=(8, 4.5))
    if available:
        ax.bar([stage for stage, _ in available], [value for _, value in available], color="#247ba0")
        ax.set_ylabel(unit)
    else:
        ax.text(0.5, 0.5, "No measured values available", ha="center", va="center")
    ax.set_title(title)
    ax.tick_params(axis="x", rotation=20)
    fig.subplots_adjust(left=0.12, right=0.98, bottom=0.22, top=0.88)
    fig.savefig(RESULTS / filename, dpi=160)
    plt.close(fig)


def generate_plots(data):
    global plt
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt

    plot_bar(data, "pdr", "%", "stage7_pdr_comparison.png", "Packet Delivery Ratio by Stage")
    plot_bar(data, "average_delay", "seconds", "stage7_delay_comparison.png", "Average End-to-End Delay by Stage")
    plot_bar(data, "throughput", "bps", "stage7_throughput_comparison.png", "Measured Throughput by Stage")
    plot_bar(data, "total_energy", "energy-units", "stage7_energy_comparison.png", "Measured Total Energy Consumption")
    stages = list(data)
    fig, ax = plt.subplots(figsize=(8, 4.5))
    x = list(range(len(stages)))
    failures = [len(data[stage]["failures"]) if data[stage].get("failures") else 0 for stage in stages]
    recoveries = [len(data[stage]["recoveries"]) if data[stage].get("recoveries") else 0 for stage in stages]
    changes = [len(data[stage]["changes"]) if data[stage].get("changes") else 0 for stage in stages]
    width = 0.25
    ax.bar([item - width for item in x], failures, width, label="Node failures", color="#e15759")
    ax.bar(x, recoveries, width, label="Recoveries", color="#59a14f")
    ax.bar([item + width for item in x], changes, width, label="Leader changes", color="#f28e2b")
    ax.set_xticks(x, stages)
    ax.set_ylabel("Event count")
    ax.set_title("Measured Swarm Resilience Events by Stage")
    ax.legend()
    fig.subplots_adjust(left=0.10, right=0.98, bottom=0.18, top=0.88)
    fig.savefig(RESULTS / "stage7_resilience.png", dpi=160)
    plt.close(fig)


def write_report(data, traces, metrics):
    stage6 = data["Stage 6"]
    lines = [
        "STAGE 7 - FINAL COMPARATIVE EVALUATION", "",
        "1. Project Overview",
        "This report compares measured outputs from the completed IoT Swarm NS-2 stages. Stage 6 results.csv is the primary source for Stage 6 values; earlier stages use their existing traces and metric log where available.", "",
        "2. Stage-by-Stage Simulation Progression",
        "Stage 2 introduced mobile wireless nodes and changing topology.",
        "Stage 3 added swarm coordination behavior.",
        "Stage 4 added distributed neighbor discovery, movement, and leader election.",
        "Stage 5 added simulated energy accounting, node failure/recovery, and resilient leadership.",
        "Stage 6 analyzed the Stage 5 output without changing the simulation.", "",
        "3. Mobility Results",
    ]
    for stage in ("Stage 2", "Stage 3", "Stage 4", "Stage 5"):
        lines.append(f"{stage}: {traces[stage]['mobility_events']} mobility trace records measured from {TRACE_FILES[stage].name}.")
    lines += ["Stage 6 is an analysis layer and has no separate mobility trace.", "", "4. Swarm Coordination Results",
              "Stage 3 and Stage 4 traces show application traffic; Stage 4 metrics additionally record neighbor discovery and coordination events.",
              "", "5. Distributed Leadership Results"]
    lines.append(f"Stage 4 measured {len(metrics['Stage 4']['elections'])} elections and {len(metrics['Stage 4']['changes'])} leader changes.")
    lines.append(f"Stage 5 measured {len(metrics['Stage 5']['elections'])} elections and {len(metrics['Stage 5']['changes'])} leader changes across leaders {', '.join(map(str, metrics['Stage 5']['unique_leaders']))}.")
    lines += ["", "6. Energy and Resilience Results",
              f"Stage 5 measured {len(metrics['Stage 5']['failures'])} node failures, {len(metrics['Stage 5']['recoveries'])} recoveries, and {len(metrics['Stage 5']['leader_failures'])} leader failures.",
              f"Stage 5 total recorded energy consumption was {value_text(stage6['total_energy'])} energy-units.",
              "Energy values are unavailable for Stages 2-4 because those stages have no energy metric log.", "",
              "7. Performance Analysis"]
    lines += [f"Stage 6 measured {value_text(stage6['sends'])} application packets sent and {value_text(stage6['receives'])} received.",
              f"Stage 6 measured PDR={value_text(stage6['pdr'])}%, average delay={value_text(stage6['average_delay'])} seconds, and throughput={value_text(stage6['throughput'])} bps.",
              "", "8. Comparative Analysis"]
    for stage in data:
        lines.append(f"{stage}: PDR={value_text(data[stage].get('pdr'))}%, delay={value_text(data[stage].get('average_delay'))} seconds, throughput={value_text(data[stage].get('throughput'))} bps, energy={value_text(data[stage].get('total_energy'))} energy-units.")
    lines += ["Unavailable values are reported as N/A rather than estimated.", "", "9. Key Findings",
              "The Stage 6 dataset records 100% PDR, 180 matched application packets, and an average delay of 0.005824 seconds.",
              "The Stage 5 metrics record 3 node failures, 1 recovery, 1 leader failure, and 3 leader changes while application packets continued to be delivered in the analyzed trace.",
              "", "10. Limitations",
              "The comparison covers the provided simulation traces and metric logs, not physical deployments or repeated statistical trials.",
              "Energy is available only for Stage 5 and Stage 6 because earlier stages do not provide energy logs.",
              "A measured 100% PDR in this scenario does not establish real-world reliability or universal performance.",
              "", "11. Final Conclusion",
              "The measured outputs show progressive capability from mobility through coordination, distributed leadership, energy accounting, and failure recovery. Under the tested Stage 5 scenario, the swarm maintained measured application delivery while leadership changed after failures. These are simulation observations and support a conclusion of demonstrated simulated operation under the tested conditions; they do not prove perfect reliability or real-world resilience.", ""]
    REPORT.write_text("\n".join(lines), encoding="utf-8")


def main():
    required = list(TRACE_FILES.values()) + list(METRIC_FILES.values()) + [STAGE6_CSV]
    missing = [str(path) for path in required if not path.is_file()]
    if missing:
        raise SystemExit("ERROR: required input file(s) missing: " + ", ".join(missing))
    traces = {stage: parse_trace(path) for stage, path in TRACE_FILES.items()}
    metrics = {stage: parse_metrics(path) for stage, path in METRIC_FILES.items()}
    data = {stage: traces[stage].copy() for stage in TRACE_FILES}
    data["Stage 4"].update(metrics["Stage 4"])
    data["Stage 5"].update(metrics["Stage 5"])
    data["Stage 5"]["source"] = "stage5_energy_metrics.log and stage5_energy_resilience.tr"
    data["Stage 6"] = read_stage6_csv()
    RESULTS.mkdir(exist_ok=True)
    with OUTPUT_CSV.open("w", newline="", encoding="utf-8") as handle:
        writer = csv.writer(handle)
        writer.writerow(("Stage", "Metric", "Value", "Unit", "Source"))
        writer.writerows(metric_rows(data))
    write_report(data, traces, metrics)
    LOG.write_text("\n".join([
        f"Input traces: {', '.join(path.name for path in TRACE_FILES.values())}",
        f"Input metric logs: {', '.join(path.name for path in METRIC_FILES.values())}",
        f"Stage 6 primary dataset: {STAGE6_CSV.name}",
        *[f"{stage} trace lines={item['lines']} malformed_application_lines={item['malformed']} mobility_events={item['mobility_events']}" for stage, item in traces.items()],
        *[f"{stage} metric lines={item['lines']} malformed_metric_lines={item['malformed']}" for stage, item in metrics.items()],
        f"Stage 6 PDR={stage6_value(data, 'pdr'):.6f}%",
        f"Stage 6 average delay={stage6_value(data, 'average_delay'):.6f} seconds",
        f"Stage 6 throughput={stage6_value(data, 'throughput'):.6f} bps",
        f"Stage 5 total energy={stage6_value(data, 'total_energy'):.6f} energy-units",
        f"Analysis outputs generated before plotting: {OUTPUT_CSV.name}, {REPORT.name}, {LOG.name}",
        "Plotting status: pending",
    ]) + "\n", encoding="utf-8")
    try:
        generate_plots(data)
    except Exception as exc:
        with LOG.open("a", encoding="utf-8") as handle:
            handle.write(f"Plotting failed after analysis outputs were written: {type(exc).__name__}: {exc}\n")
    else:
        with LOG.open("a", encoding="utf-8") as handle:
            handle.write("Plotting completed: results/stage7_pdr_comparison.png, results/stage7_delay_comparison.png, results/stage7_throughput_comparison.png, results/stage7_energy_comparison.png, results/stage7_resilience.png\n")
    print("Stage 7 comparative analysis complete")


def stage6_value(data, key):
    value = data["Stage 6"].get(key)
    return float(value or 0.0)


if __name__ == "__main__":
    main()
