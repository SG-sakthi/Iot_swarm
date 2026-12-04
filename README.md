sara# IoT Swarm Simulation with NS-2.35

## Project Objective

This project develops and evaluates a five-node wireless IoT swarm in progressive stages. The work starts with static AODV communication, adds mobility and coordination, then introduces distributed leadership, energy-aware failure handling, trace analysis, and final comparison. Stages 1-5 are simulations; Stages 6-7 analyze their recorded outputs.

## Problem Statement

Wireless IoT nodes must communicate while topology changes, neighbors move, leaders fail, and node energy declines. The project models these concerns in NS-2.35 and measures packet delivery, delay, throughput, energy use, failure/recovery events, and leadership changes under the supplied scenarios.

## Technologies and Tools

- NS-2.35, Tcl/OTcl, TclCL, and wireless trace output
- AODV routing, UDP/CBR application traffic, and Python 3 analysis
- Python standard library for parsing and CSV/report generation
- Matplotlib with the non-interactive `Agg` backend for graphs
- Docker and Docker Compose support through `Dockerfile` and `docker-compose.yml`
- Local virtual environment `.venv/` for Python analysis dependencies

## NS-2.35 Environment

The bundled environment contains Tcl 8.5.10, Tk 8.5.10, OTcl 1.14, TclCL 1.20, NS-2.35, and the NS-2 wireless components. The project was prepared for an Ubuntu 20.04 container with gcc-9/g++-9. The complete installation is retained in `ns-allinone-2.35/`.

## Common Architecture and Topology

Each simulation has five wireless nodes in a 500 m x 500 m area. Node 0 is the application source and Node 4 is the application destination; Nodes 1-3 provide wireless relay paths. The initial arrangement is:

```text
Node 0 (100,200)    Node 1 (200,250)    Node 2 (300,200)
       \               |               /
                     Node 4 (300,100)  <- destination
                        |
                     Node 3 (400,250)
```

The common network stack uses AODV, IEEE 802.11 (`Mac/802_11`), `Phy/WirelessPhy`, `Channel/WirelessChannel`, `Propagation/TwoRayGround`, an omni-directional antenna, and `Queue/DropTail/PriQueue` with a 50-packet queue. Application traffic is UDP/CBR from Node 0 to Node 4, using 512-byte packets at a 0.1-second interval in the mobile stages.

## Stage Progression

### Stage 1: Static IoT Swarm

`iot_swarm.tcl` models five fixed wireless nodes using AODV and UDP/CBR traffic. It establishes the base topology, routing, wireless stack, and trace format without mobility.

### Stage 2: Mobile IoT Swarm

`stage2_mobile_swarm.tcl` adds `setdest` mobility within the same 500 m x 500 m area. Node 0 moves toward the right, Node 1 toward the upper-right, Node 2 toward the lower-right, Node 3 toward the center and upper-left, and Node 4 toward the lower-left. Its trace records the resulting topology changes.

### Stage 3: Basic Swarm Coordination

`stage3_swarm_coordination.tcl` adds swarm coordination traffic and coordination behavior on top of the mobile AODV/CBR network. The trace contains both application traffic and coordination traffic; analysis filters the application flow by its source-destination address tuple.

### Stage 4: Distributed Coordination and Leadership

`stage4_distributed_swarm.tcl` adds neighbor discovery, distributed leader election, heartbeats, membership updates, and movement toward the elected leader. `stage4_swarm_metrics.log` records these logical coordination events. Leader selection uses neighbor count with node ID as the tie-breaker.

### Stage 5: Energy and Failure Resilience

`stage5_energy_resilience.tcl` extends Stage 4 with per-node simulated energy state. Nodes receive initial energy, lose energy at scheduled update intervals according to their modeled workload, and become unavailable when their configured critical threshold is reached. Failure events remove nodes from neighbor discovery and election. A recovery event restores a node's energy and records its swarm rejoin. If the leader fails, the next election selects an alive replacement and records the leader change. The existing AODV/CBR operation and mobility remain part of the simulation.

### Stage 6: Performance Analysis

`analyze_stage6.py` reads the existing Stage 5 trace and metrics log. It parses AGT-layer application CBR sends and receives, matches sequence identifiers for delay, calculates throughput from received trace data, and extracts energy, failure, recovery, and leadership metrics. `plot_stage6.py` creates four graphs without changing simulation data.

### Stage 7: Comparative and Final Evaluation

`stage7_comparative_analysis.py` compares measured Stage 2-5 traces and metric logs and uses `stage6_results.csv` as the primary Stage 6 dataset. It reports unavailable earlier metrics as `N/A`, writes a stage-by-stage CSV and final report, and generates five comparison graphs. Stage 6 remains an analysis layer over Stage 5, not a separate simulation.

## Mobility, Coordination, and Leadership

Mobility is represented by NS-2 `setdest` commands. The resulting `M` trace records are observations of movement commands and positions. Coordination uses logical neighbor discovery within the configured radius, periodic heartbeats, member updates, and movement decisions. Leadership is elected from current alive-node neighbor counts, with the highest node ID breaking ties. Election, leader-change, and leader-failure records are kept in machine-readable metric logs.

## Energy Model and Resilience

The Stage 5 model is a simulation-level energy accounting model, not a claim about a physical radio battery. It records `ENERGY_INIT`, periodic `ENERGY_UPDATE`, `NODE_FAILURE`, `NODE_RECOVERY`, and `LEADER_FAILURE` events. The analysis uses recorded consumption and threshold-triggered events; it does not infer failure merely from an energy value of zero.

## Performance Metrics

Stage 6 and Stage 7 calculate application-level packet delivery ratio, matched end-to-end delay statistics, received application data, throughput in bps/Kbps, per-node and total energy consumption, node failures, recoveries, first failure time, elections, leader changes, leader failures, unique leaders, and leader timelines. Routing-layer forwarding is excluded from application packet counts.

## Final Measured Results

The following values are taken from the existing Stage 6 analysis and Stage 5 metrics; no new simulation was run during documentation cleanup:

| Metric | Measured value |
|---|---:|
| Packets sent | 180 |
| Packets received | 180 |
| Packet delivery ratio | 100% |
| Average end-to-end delay | 0.005824 seconds |
| Throughput | 42783.669521 bps |
| Total energy consumed | 389 energy-units |
| Node failures | 3 |
| Node recoveries | 1 |
| Leader failures | 1 |
| Leader changes | 3 |
| Unique leaders | 4 |

These are measurements for the supplied simulation scenario. They do not prove perfect reliability or real-world resilience.

## Generated Graphs

Stage 6 graphs:

- `results/stage6_pdr.png`
- `results/stage6_throughput.png`
- `results/stage6_energy.png`
- `results/stage6_leader_events.png`

Stage 7 graphs:

- `results/stage7_pdr_comparison.png`
- `results/stage7_delay_comparison.png`
- `results/stage7_throughput_comparison.png`
- `results/stage7_energy_comparison.png`
- `results/stage7_resilience.png`

## Actual Project Structure

```text
/home/sakthi/Iot_swarm/
├── README.md
├── Dockerfile
├── docker-compose.yml
├── test_env.sh
├── iot_swarm.tcl                         # Stage 1 simulation
├── iot_swarm.tr                          # Stage 1 trace
├── stage2_mobile_swarm.tcl               # Stage 2 simulation
├── stage2_mobile_swarm.tr                # Stage 2 trace
├── stage3_swarm_coordination.tcl         # Stage 3 simulation
├── stage3_swarm_coordination.tr           # Stage 3 trace
├── stage4_distributed_swarm.tcl          # Stage 4 simulation
├── stage4_distributed_swarm.tr           # Stage 4 trace
├── stage4_swarm_metrics.log              # Stage 4 metrics
├── stage5_energy_resilience.tcl          # Stage 5 simulation
├── stage5_energy_resilience.tr           # Stage 5 trace
├── stage5_energy_metrics.log             # Stage 5 metrics
├── analyze_stage6.py                     # Stage 6 analysis
├── plot_stage6.py                        # Stage 6 plots
├── stage6_results.csv                    # Stage 6 metrics
├── stage6_summary.txt                    # Stage 6 summary
├── stage6_analysis.log                   # Stage 6 log
├── stage7_comparative_analysis.py        # Stage 7 analysis and plots
├── stage7_comparison.csv                 # Stage 7 comparison
├── stage7_final_report.txt               # Stage 7 report
├── stage7_analysis.log                   # Stage 7 log
├── results/                              # Stage 6 and Stage 7 PNGs
├── scripts/env.sh                        # Container environment helper
├── simulations/                          # Container copies of Stage 1-2 inputs/data
├── ns-allinone-2.35/                     # Bundled NS-2.35 installation
└── .venv/                                # Local Python analysis environment
```

The root Stage 2 Tcl and trace files are byte-identical to `simulations/stage2_mobile_swarm.tcl` and `simulations/stage2_mobile_swarm.tr`; both copies are intentionally retained for the current container workflow.

## Running the Simulations

Run from the project directory. The Docker workflow is configured for the Stage 1-2 files in `simulations/`:

```bash
cd ~/Iot_swarm
docker compose run --rm ns2 bash -c '
  source /home/scripts/env.sh
  cd /home/simulations
  /opt/ns-allinone-2.35/ns-2.35/ns iot_swarm.tcl
'
```

Use the same command with `stage2_mobile_swarm.tcl` for Stage 2. Stage 3-5 Tcl scripts and their completed traces are kept at the project root. They should be run only when a fresh simulation is intentionally required; the Stage 6-7 analyses consume the existing recorded outputs.

## Viewing a NAM Animation

From a Linux desktop session with a local X11 display, open the Stage 5 animation with:

```bash
bash scripts/run_nam.sh
```

The launcher defaults to `simulations/stage5_energy_resilience.nam`. Pass another `.nam` filename from `simulations/` to open a different trace. It runs NAM as the desktop user's UID/GID so the X server accepts the connection, and sets a writable `HOME` for NAM's port file.

## Running Stage 6 Analysis

```bash
cd ~/Iot_swarm
source .venv/bin/activate
python3 analyze_stage6.py
python3 plot_stage6.py
```

The analyzer writes `stage6_results.csv`, `stage6_summary.txt`, and `stage6_analysis.log`. The plotting script writes the four Stage 6 PNGs using the `Agg` backend.

## Running Stage 7 Comparative Analysis

```bash
cd ~/Iot_swarm
source .venv/bin/activate
python3 stage7_comparative_analysis.py
```

This writes the Stage 7 CSV, report, log, and five comparison PNGs. It checks required inputs and preserves `N/A` for metrics unavailable in earlier stages.

## Limitations

- Results represent the supplied NS-2 scenarios and are not repeated statistical trials.
- Energy accounting is a simulated workload model, not a physical battery or radio calibration.
- Energy and failure metrics are unavailable for Stages 2-4 because those stages have no corresponding energy metric logs.
- Stage 3 and Stage 4 traces include coordination traffic in addition to the application flow; the analysis explicitly filters the application flow.
- A 100% PDR in one simulation scenario does not establish real-world reliability.

## Final Conclusion

The completed project demonstrates a progressive simulation and evaluation workflow: static communication, mobility, coordination, distributed leadership, energy accounting, failure recovery, performance analysis, and cross-stage comparison. The recorded Stage 5/6 results show continued simulated application delivery alongside measured node failures, recovery, and leader changes. These observations support the tested simulation scenario only; they do not prove perfect reliability or general real-world swarm resilience.
