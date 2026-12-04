#!/usr/bin/env tclsh
# IoT Swarm Simulation - Stage 5: Energy-aware and failure-resilient swarm
# Extends the Stage 4 wireless AODV/CBR topology with simulated node energy,
# failure detection, recovery, membership maintenance, and re-election.

Agent/TCP set tcpTick_ 0.1
Mac/802_11 set bugFix_timer_ false
LL set mindelay_ 50us
LL set delay_ 25us
LL set bandwidth_ 0
Agent/Null set sport_ 0; Agent/Null set dport_ 0
Agent/CBR set sport_ 0; Agent/CBR set dport_ 0
Queue/DropTail/PriQueue set Prefer_Routing_Protocols 1
Antenna/OmniAntenna set X_ 0; Antenna/OmniAntenna set Y_ 0; Antenna/OmniAntenna set Z_ 1.5
Antenna/OmniAntenna set Gt_ 1.0; Antenna/OmniAntenna set Gr_ 1.0
Phy/WirelessPhy set CPThresh_ 10.0; Phy/WirelessPhy set CSThresh_ 1.559e-11
Phy/WirelessPhy set RXThresh_ 3.652e-10; Phy/WirelessPhy set Rb_ 2*1e6
Phy/WirelessPhy set Pt_ 0.28183815; Phy/WirelessPhy set freq_ 914e+6; Phy/WirelessPhy set L_ 1.0

set val(chan) Channel/WirelessChannel
set val(prop) Propagation/TwoRayGround
set val(netif) Phy/WirelessPhy
set val(mac) Mac/802_11
set val(ifq) Queue/DropTail/PriQueue
set val(ll) LL
set val(ant) Antenna/OmniAntenna
set val(x) 500; set val(y) 500; set val(ifqlen) 50
set val(nn) 5; set val(rtg) AODV; set val(stop) 20.0
set val(tr) "stage5_energy_resilience.tr"
set val(metrics_file) "stage5_energy_metrics.log"
set val(coord_radius) 150.0
set val(energy_interval) 0.5
set val(metric_interval) 1.0
set val(critical_energy) 12.0
set val(recovery_time) 13.0

set ns_ [new Simulator]
set tracefd [open $val(tr) w]
$ns_ trace-all $tracefd
set namfd [open stage5_energy_resilience.nam w]
$ns_ namtrace-all-wireless $namfd $val(x) $val(y)
set metrics_fd [open $val(metrics_file) w]
puts $metrics_fd "# Stage 5 machine-readable energy and resilience metrics"
puts $metrics_fd "# Format: EVENT time=<t> key=value ..."
set topo [new Topography]
$topo load_flatgrid $val(x) $val(y)
set god_ [create-god $val(nn)]; $god_ off
set chan [new $val(chan)]
$ns_ node-config -adhocRouting $val(rtg) -llType $val(ll) -macType $val(mac) \
    -ifqType $val(ifq) -ifqLen $val(ifqlen) -antType $val(ant) -propType $val(prop) \
    -phyType $val(netif) -channel $chan -topoInstance $topo \
    -agentTrace ON -routerTrace ON -macTrace OFF

for {set i 0} {$i < $val(nn)} {incr i} {
    set node_($i) [$ns_ node]
    $node_($i) set id_ $i
    $node_($i) set address_ $i
}

array set swarm_x {}; array set swarm_y {}
array set swarm_neighbors {}; array set swarm_leader {}
array set swarm_state {}; array set swarm_last_hb {}
array set energy {}; array set node_alive {}; array set failure_logged {}
for {set i 0} {$i < $val(nn)} {incr i} {
    set swarm_x($i) 0.0; set swarm_y($i) 0.0
    set swarm_neighbors($i) 0; set swarm_leader($i) -1
    set swarm_state($i) member; set swarm_last_hb($i) 0.0
    set energy($i) 100.0; set node_alive($i) 1; set failure_logged($i) 0
}
# Node 2 has a lower reserve so its leader failure is observable.
set energy(2) 28.0
set swarm_current_leader -1
set swarm_prev_leader -1
set swarm_election_count 0
set swarm_leader_changes 0

set positions {{100.0 200.0} {200.0 250.0} {300.0 200.0} {400.0 250.0} {300.0 100.0}}
for {set i 0} {$i < $val(nn)} {incr i} {
    set p [lindex $positions $i]
    $node_($i) set X_ [lindex $p 0]; $node_($i) set Y_ [lindex $p 1]; $node_($i) set Z_ 0.0
    $ns_ initial_node_pos $node_($i) 20
    set swarm_x($i) [lindex $p 0]; set swarm_y($i) [lindex $p 1]
}
puts $tracefd "M 0.0 nn:$val(nn) x:$val(x) y:$val(y) rp:$val(rtg)"
for {set i 0} {$i < $val(nn)} {incr i} {
    puts $metrics_fd "ENERGY_INIT time=0 node=$i energy=$energy($i)"
}

# Preserve Stage 4 mobility and its changing wireless topology.
$ns_ at 2.0 "$node_(0) setdest 250.0 200.0 10.0"
$ns_ at 8.0 "$node_(0) setdest 400.0 150.0 8.0"
$ns_ at 3.0 "$node_(1) setdest 350.0 350.0 12.0"
$ns_ at 10.0 "$node_(1) setdest 450.0 400.0 6.0"
$ns_ at 4.0 "$node_(2) setdest 400.0 100.0 10.0"
$ns_ at 11.0 "$node_(2) setdest 450.0 50.0 7.0"
$ns_ at 5.0 "$node_(3) setdest 250.0 300.0 15.0"
$ns_ at 12.0 "$node_(3) setdest 150.0 350.0 10.0"
$ns_ at 6.0 "$node_(4) setdest 200.0 50.0 12.0"
$ns_ at 13.0 "$node_(4) setdest 100.0 30.0 8.0"

set udp_app [new Agent/UDP]; $ns_ attach-agent $node_(0) $udp_app
set null_app [new Agent/Null]; $ns_ attach-agent $node_(4) $null_app
$ns_ connect $udp_app $null_app
set cbr_app [new Application/Traffic/CBR]
$cbr_app set packetSize_ 512; $cbr_app set interval_ 0.1; $cbr_app set maxpkts_ 20000
$cbr_app attach-agent $udp_app

proc update_positions {} {
    global node_ val swarm_x swarm_y
    for {set i 0} {$i < $val(nn)} {incr i} {
        set swarm_x($i) [$node_($i) set X_]
        set swarm_y($i) [$node_($i) set Y_]
    }
}
proc distance {x1 y1 x2 y2} {
    set dx [expr {$x1 - $x2}]; set dy [expr {$y1 - $y2}]
    return [expr {sqrt($dx*$dx + $dy*$dy)}]
}
proc discover_neighbors {} {
    global ns_ val swarm_x swarm_y swarm_neighbors node_alive metrics_fd
    update_positions
    for {set i 0} {$i < $val(nn)} {incr i} {
        set count 0
        if {$node_alive($i)} {
            for {set j 0} {$j < $val(nn)} {incr j} {
                if {$i != $j && $node_alive($j)} {
                    if {[distance $swarm_x($i) $swarm_y($i) $swarm_x($j) $swarm_y($j)] <= $val(coord_radius)} { incr count }
                }
            }
        }
        set swarm_neighbors($i) $count
        puts $metrics_fd "SWARM_NEIGHBORS time=[$ns_ now] node=$i neighbors=$count alive=$node_alive($i)"
    }
    flush $metrics_fd
}
proc elect_leader {} {
    global ns_ val swarm_neighbors node_alive swarm_current_leader swarm_prev_leader
    global swarm_election_count swarm_leader_changes swarm_state swarm_leader metrics_fd
    incr swarm_election_count; set swarm_prev_leader $swarm_current_leader
    set best_node -1; set best_score -1
    for {set i 0} {$i < $val(nn)} {incr i} {
        if {$node_alive($i) && ($swarm_neighbors($i) > $best_score || ($swarm_neighbors($i) == $best_score && $i > $best_node))} {
            set best_node $i; set best_score $swarm_neighbors($i)
        }
    }
    set swarm_current_leader $best_node
    puts $metrics_fd "SWARM_ELECTION time=[$ns_ now] leader=$best_node score=$best_score"
    if {$swarm_prev_leader != -1 && $best_node != $swarm_prev_leader} {
        incr swarm_leader_changes
        puts $metrics_fd "SWARM_LEADER_CHANGE time=[$ns_ now] old=$swarm_prev_leader new=$best_node"
    }
    for {set i 0} {$i < $val(nn)} {incr i} {
        set swarm_leader($i) $best_node
        if {!$node_alive($i)} { set swarm_state($i) failed
        } elseif {$i == $best_node} { set swarm_state($i) leader
        } else { set swarm_state($i) member }
    }
    flush $metrics_fd
}
proc update_energy {} {
    global ns_ val energy node_alive failure_logged swarm_current_leader metrics_fd
    set now [$ns_ now]
    for {set i 0} {$i < $val(nn)} {incr i} {
        if {$node_alive($i)} {
            # Baseline sensing plus radio workload; node 2's reserve depletes first.
            set drain 2.0
            if {$i == 0 || $i == 4} { set drain 2.5 }
            if {$i == 2} { set drain 3.0 }
            set energy($i) [expr {max(0.0, $energy($i) - $drain)}]
            puts $metrics_fd "ENERGY_UPDATE time=$now node=$i energy=$energy($i) consumption=$drain"
            if {$energy($i) <= $val(critical_energy)} {
                set node_alive($i) 0
                set failure_logged($i) 1
                puts $metrics_fd "NODE_FAILURE time=$now node=$i reason=energy_depleted energy=$energy($i)"
                if {$i == $swarm_current_leader} { puts $metrics_fd "LEADER_FAILURE time=$now node=$i" }
            }
        }
    }
    flush $metrics_fd
}
proc recover_node {node_id} {
    global ns_ energy node_alive failure_logged metrics_fd swarm_state
    if {!$node_alive($node_id)} {
        set node_alive($node_id) 1; set energy($node_id) 55.0
        set failure_logged($node_id) 0; set swarm_state($node_id) member
        puts $metrics_fd "NODE_RECOVERY time=[$ns_ now] node=$node_id energy=$energy($node_id)"
        puts $metrics_fd "SWARM_MEMBER_UPDATE time=[$ns_ now] node=$node_id action=rejoin"
        flush $metrics_fd
    }
}
proc log_metrics {} {
    global ns_ val energy node_alive swarm_current_leader swarm_neighbors swarm_state metrics_fd
    for {set i 0} {$i < $val(nn)} {incr i} {
        puts $metrics_fd "METRIC time=[$ns_ now] node=$i energy=$energy($i) alive=$node_alive($i) leader=$swarm_current_leader neighbors=$swarm_neighbors($i) state=$swarm_state($i)"
    }
    flush $metrics_fd
}
proc leader_heartbeat {} {
    global ns_ swarm_current_leader node_alive val metrics_fd
    if {$swarm_current_leader == -1 || !$node_alive($swarm_current_leader)} return
    puts $metrics_fd "SWARM_HEARTBEAT time=[$ns_ now] leader=$swarm_current_leader"
    for {set i 0} {$i < $val(nn)} {incr i} {
        if {$i != $swarm_current_leader && $node_alive($i)} { puts $metrics_fd "SWARM_MEMBER_UPDATE time=[$ns_ now] node=$i leader=$swarm_current_leader" }
    }
    flush $metrics_fd
}

$ns_ at 1.0 "$cbr_app start"
$ns_ at 19.0 "$cbr_app stop"
for {set t 1.0} {$t < 20.0} {set t [expr {$t + $val(energy_interval)}]} { $ns_ at $t "update_energy" }
for {set t 2.0} {$t < 19.0} {set t [expr {$t + 1.0}]} { $ns_ at $t "discover_neighbors" }
for {set t 3.0} {$t < 20.0} {set t [expr {$t + 2.0}]} { $ns_ at $t "elect_leader" }
for {set t 4.0} {$t < 20.0} {set t [expr {$t + 2.0}]} { $ns_ at $t "leader_heartbeat" }
for {set t 1.0} {$t < 20.0} {set t [expr {$t + $val(metric_interval)}]} { $ns_ at $t "log_metrics" }
$ns_ at 13.0 "recover_node 2"
$ns_ at 19.9 "finish"
proc finish {} {
    global ns_ tracefd namfd metrics_fd val swarm_election_count swarm_leader_changes
    $ns_ flush-trace
    close $tracefd
    close $namfd
    puts $metrics_fd "# Simulation completed"
    puts $metrics_fd "# Total elections: $swarm_election_count"
    puts $metrics_fd "# Total leader changes: $swarm_leader_changes"
    flush $metrics_fd; close $metrics_fd
    puts "Stage 5 completed successfully: $val(tr), $val(metrics_file)"
    exit 0
}
puts "Starting Stage 5: Energy-aware and failure-resilient IoT swarm simulation..."
$ns_ run
