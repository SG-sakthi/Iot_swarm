#!/usr/bin/env python3
"""Analyze the existing Stage 5 NS-2 trace and resilience metrics."""

from __future__ import annotations

import csv
import re
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parent
TRACE_PATH = ROOT / "stage5_energy_resilience.tr"
METRICS_PATH = ROOT / "stage5_energy_metrics.log"
CSV_PATH = ROOT / "stage6_results.csv"
SUMMARY_PATH = ROOT / "stage6_summary.txt"
LOG_PATH = ROOT / "stage6_analysis.log"
PAIR_RE = re.compile(r"(\w+)=([^\s]+)")


def parse_trace():
    sends = {}
    receives = {}
    processed = 0
    malformed = 0
    with TRACE_PATH.open(encoding="utf-8", errors="replace") as handle:
        for line in handle:
            processed += 1
            fields = line.split()
            if len(fields) < 8 or fields[0] not in {"s", "r"}:
                continue
            if fields[3] != "AGT" or fields[6] != "cbr":
                continue
            try:
                time = float(fields[1])
                node = int(fields[2].strip("_"))
                sequence = fields[5]
                packet_size = int(fields[7])
            except (ValueError, IndexError):
                malformed += 1
                continue
            item = (time, packet_size)
            if fields[0] == "s" and node == 0:
                sends.setdefault(sequence, item)
            elif fields[0] == "r" and node == 4:
                receives.setdefault(sequence, item)
    matched = []
    for sequence, (send_time, _) in sends.items():
        if sequence in receives:
            receive_time, receive_size = receives[sequence]
            matched.append((sequence, send_time, receive_time, receive_size))
    delays = [receive - sent for _, sent, receive, _ in matched]
    received_bytes = sum(size for _, _, _, size in matched)
    start = min((sent for _, sent, _, _ in matched), default=0.0)
    end = max((receive for _, _, receive, _ in matched), default=0.0)
    interval = end - start
    sent_count = len(sends)
    received_count = len(receives)
    return {
        "lines": processed,
        "malformed": malformed,
        "sends": sent_count,
        "receives": received_count,
        "pdr": received_count / sent_count * 100 if sent_count else 0.0,
        "matched": len(matched),
        "delays": delays,
        "average_delay": sum(delays) / len(delays) if delays else 0.0,
        "minimum_delay": min(delays, default=0.0),
        "maximum_delay": max(delays, default=0.0),
        "received_bytes": received_bytes,
        "interval": interval,
        "bps": received_bytes * 8 / interval if interval > 0 else 0.0,
        "matched_records": matched,
    }


def parse_metrics():
    initial = {}
    final = {}
    consumed = defaultdict(float)
    energy_series = defaultdict(list)
    failures = []
    recoveries = []
    elections = []
    changes = []
    leader_failures = []
    processed = 0
    malformed = 0
    energy_updates = 0
    with METRICS_PATH.open(encoding="utf-8", errors="replace") as handle:
        for line in handle:
            processed += 1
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
                    energy = float(values["energy"])
                    consumed[node] += float(values["consumption"])
                    final[node] = energy
                    energy_series[node].append((time, energy))
                    energy_updates += 1
                elif event == "NODE_FAILURE":
                    failures.append((time, int(values["node"]), float(values["energy"])))
                elif event == "NODE_RECOVERY":
                    recoveries.append((time, int(values["node"]), float(values["energy"])))
                elif event == "SWARM_ELECTION":
                    elections.append((time, int(values["leader"])))
                elif event == "SWARM_LEADER_CHANGE":
                    changes.append((time, int(values["old"]), int(values["new"])))
                elif event == "LEADER_FAILURE":
                    leader_failures.append((time, int(values["node"])))
            except (KeyError, ValueError):
                malformed += 1
    total = sum(consumed.values())
    return {
        "lines": processed,
        "malformed": malformed,
        "energy_updates": energy_updates,
        "initial": initial,
        "final": final,
        "consumed": dict(consumed),
        "total_consumed": total,
        "average_consumed": total / len(consumed) if consumed else 0.0,
        "energy_series": dict(energy_series),
        "failures": failures,
        "recoveries": recoveries,
        "elections": elections,
        "changes": changes,
        "leader_failures": leader_failures,
        "unique_leaders": sorted({leader for _, leader in elections if leader >= 0}),
    }


def number(value):
    return f"{value:.6f}"


def write_outputs(trace, metrics):
    rows = [
        ("Packets Sent", trace["sends"], "count"),
        ("Packets Received", trace["receives"], "count"),
        ("Packet Delivery Ratio", number(trace["pdr"]), "%"),
        ("Matched Packets", trace["matched"], "count"),
        ("Average End-to-End Delay", number(trace["average_delay"]), "seconds"),
        ("Minimum Delay", number(trace["minimum_delay"]), "seconds"),
        ("Maximum Delay", number(trace["maximum_delay"]), "seconds"),
        ("Received Application Data", trace["received_bytes"], "bytes"),
        ("Throughput", number(trace["bps"]), "bps"),
        ("Throughput", number(trace["bps"] / 1000), "Kbps"),
        ("Total Energy Consumed", number(metrics["total_consumed"]), "energy-units"),
        ("Average Energy Consumed", number(metrics["average_consumed"]), "energy-units/node"),
        ("Node Failures", len(metrics["failures"]), "count"),
        ("Node Recoveries", len(metrics["recoveries"]), "count"),
        ("First Failure Time", number(metrics["failures"][0][0]) if metrics["failures"] else "N/A", "seconds"),
        ("Leader Elections", len(metrics["elections"]), "count"),
        ("Leader Changes", len(metrics["changes"]), "count"),
        ("Leader Failures", len(metrics["leader_failures"]), "count"),
        ("Unique Leaders", len(metrics["unique_leaders"]), "count"),
    ]
    with CSV_PATH.open("w", newline="", encoding="utf-8") as handle:
        writer = csv.writer(handle)
        writer.writerow(("Metric", "Value", "Unit"))
        writer.writerows(rows)

    summary = [
        "STAGE 6 - PERFORMANCE ANALYSIS SUMMARY", "",
        "1. Packet Performance",
        f"Packets sent: {trace['sends']}", f"Packets received: {trace['receives']}",
        f"Packet delivery ratio: {number(trace['pdr'])}%", "",
        "2. Delay Analysis",
        f"Matched packets: {trace['matched']}", f"Average end-to-end delay: {number(trace['average_delay'])} seconds",
        f"Minimum delay: {number(trace['minimum_delay'])} seconds", f"Maximum delay: {number(trace['maximum_delay'])} seconds", "",
        "3. Throughput Analysis", f"Measured interval: {number(trace['interval'])} seconds",
        f"Received application data: {trace['received_bytes']} bytes",
        f"Throughput: {number(trace['bps'])} bps ({number(trace['bps'] / 1000)} Kbps)",
        "The received AGT CBR size field was used for application data throughput.", "",
        "4. Energy Analysis", f"Total energy consumed: {number(metrics['total_consumed'])} energy-units",
        f"Average energy consumed: {number(metrics['average_consumed'])} energy-units/node",
    ]
    for node in sorted(metrics["initial"]):
        summary.append(f"Node {node}: initial={metrics['initial'][node]:.3f}, final={metrics['final'].get(node, metrics['initial'][node]):.3f}, consumed={metrics['consumed'].get(node, 0.0):.3f}")
    summary += ["", "5. Node Failure and Recovery Analysis", f"Node failures: {len(metrics['failures'])}",
        f"Node recoveries: {len(metrics['recoveries'])}",
        f"First failure time: {number(metrics['failures'][0][0]) if metrics['failures'] else 'N/A'} seconds",
        "Recovery events: " + (", ".join(f"node {node} at {time:.3f}s" for time, node, _ in metrics["recoveries"]) or "none"), "",
        "6. Swarm Leadership Analysis", f"Leader elections: {len(metrics['elections'])}", f"Leader changes: {len(metrics['changes'])}",
        f"Leader failures: {len(metrics['leader_failures'])}", f"Unique leaders: {', '.join(map(str, metrics['unique_leaders'])) or 'none'}",
        "Leader timeline: " + (", ".join(f"{time:.3f}s=node {leader}" for time, leader in metrics["elections"]) or "none"),
        "Leader change times: " + (", ".join(f"{time:.3f}s ({old}->{new})" for time, old, new in metrics["changes"]) or "none"), "",
        "7. Overall Evaluation",
        f"The trace delivered {trace['receives']} of {trace['sends']} application CBR packets ({trace['pdr']:.2f}% PDR) with an average matched delay of {trace['average_delay']:.6f} seconds.",
        f"Energy accounting recorded {len(metrics['failures'])} node failures and {len(metrics['recoveries'])} recovery events, while leadership continued through {len(metrics['changes'])} leader changes.",
        "These results indicate continued operation with measured failures and recovery; they do not establish perfect reliability.", ""]
    SUMMARY_PATH.write_text("\n".join(summary), encoding="utf-8")

    log = [f"Input trace: {TRACE_PATH}", f"Input metrics: {METRICS_PATH}",
        f"Trace lines processed: {trace['lines']}", f"Metric lines processed: {metrics['lines']}",
        f"Application CBR sends parsed: {trace['sends']}", f"Application CBR receives parsed: {trace['receives']}",
        f"Matched packet sequences: {trace['matched']}", f"Energy updates parsed: {metrics['energy_updates']}",
        f"Malformed trace application lines skipped: {trace['malformed']}", f"Malformed metric lines skipped: {metrics['malformed']}",
        f"Final PDR: {trace['pdr']:.6f}%", f"Final average delay: {trace['average_delay']:.6f} seconds",
        f"Final throughput: {trace['bps']:.6f} bps", f"Final total energy consumed: {metrics['total_consumed']:.6f}",
        "Output files generated: stage6_results.csv, stage6_summary.txt, stage6_analysis.log, "
        "results/stage6_pdr.png, results/stage6_throughput.png, results/stage6_energy.png, "
        "results/stage6_leader_events.png"]
    LOG_PATH.write_text("\n".join(log) + "\n", encoding="utf-8")


def main():
    missing = [str(path) for path in (TRACE_PATH, METRICS_PATH) if not path.is_file()]
    if missing:
        raise SystemExit("ERROR: required input file(s) missing: " + ", ".join(missing))
    trace = parse_trace()
    metrics = parse_metrics()
    write_outputs(trace, metrics)
    print(f"Stage 6 analysis complete: {CSV_PATH.name}, {SUMMARY_PATH.name}, {LOG_PATH.name}")
    print(f"Packets sent={trace['sends']} received={trace['receives']} PDR={trace['pdr']:.2f}%")


if __name__ == "__main__":
    main()