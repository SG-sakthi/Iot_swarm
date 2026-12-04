#!/usr/bin/env tclsh
# IoT Swarm Simulation - Stage 4: Distributed Swarm Coordination
# 5 wireless IoT nodes with mobility, AODV routing, 802.11 MAC, TwoRayGround propagation
# UDP/CBR traffic from Node 0 to Node 4 (application traffic)
# PLUS distributed swarm coordination: neighbor discovery, leader election,
# heartbeat, and coordinated movement toward leader

# ======================================================================
# Global Configuration
# ======================================================================
Agent/TCP set tcpTick_ 0.1
Agent/TCP set rfc2988_ false
Agent/TCP set precisionReduce_ false
Agent/TCP set rtxcur_init_ 6.0
Agent/TCP set updated_rttvar_ false
Agent/TCP set minrto_ 1
Agent/TCP set windowInit_ 1
Agent/TCP set singledup_ 0
Mac/802_11 set bugFix_timer_ false

# Link Layer settings
LL set mindelay_ 50us
LL set delay_ 25us
LL set bandwidth_ 0

# Agent ports - explicitly set to 0 for application traffic
Agent/Null set sport_ 0; Agent/Null set dport_ 0
Agent/CBR set sport_ 0; Agent/CBR set dport_ 0
Agent/TCPSink set sport_ 0; Agent/TCPSink set dport_ 0
Agent/TCP set sport_ 0; Agent/TCP set dport_ 0; Agent/TCP set packetSize_ 1460

Queue/DropTail/PriQueue set Prefer_Routing_Protocols 1

# Antenna - unity gain, omni-directional
Antenna/OmniAntenna set X_ 0; Antenna/OmniAntenna set Y_ 0; Antenna/OmniAntenna set Z_ 1.5
Antenna/OmniAntenna set Gt_ 1.0; Antenna/OmniAntenna set Gr_ 1.0

# Wireless PHY - Lucent WaveLAN DSSS radio interface
Phy/WirelessPhy set CPThresh_ 10.0; Phy/WirelessPhy set CSThresh_ 1.559e-11
Phy/WirelessPhy set RXThresh_ 3.652e-10; Phy/WirelessPhy set Rb_ 2*1e6
Phy/WirelessPhy set Pt_ 0.28183815; Phy/WirelessPhy set freq_ 914e+6; Phy/WirelessPhy set L_ 1.0

# ======================================================================
# Simulation Parameters
# ======================================================================
set val(chan) Channel/WirelessChannel; set val(prop) Propagation/TwoRayGround
set val(netif) Phy/WirelessPhy; set val(mac) Mac/802_11
set val(ifq) Queue/DropTail/PriQueue; set val(ll) LL
set val(ant) Antenna/OmniAntenna; set val(x) 500; set val(y) 500
set val(ifqlen) 50; set val(nn) 5; set val(rtg) AODV; set val(stop) 20.0
set val(tr) "stage4_distributed_swarm.tr"

# Swarm coordination parameters
set val(swarm_port) 9999       ;# Distinct port for swarm HELLO traffic
set val(swarm_pktsize) 64      ;# Small packet size for HELLO messages (bytes)
set val(swarm_interval) 1.0    ;# HELLO interval in seconds
set val(swarm_start) 2.0       ;# Start swarm coordination after 2 seconds

# ======================================================================
# SWARM COORDINATION PARAMETERS (Stage 4)
# ======================================================================
set val(coord_radius) 150.0    ;# Coordination radius in meters
set val(neighbor_interval) 1.0 ;# Neighbor discovery interval (seconds)
set val(election_interval) 3.0 ;# Leader election interval (seconds)
set val(heartbeat_interval) 2.0 ;# Leader heartbeat interval (seconds)
set val(move_interval) 4.0     ;# Swarm movement interval (seconds)
set val(move_speed) 5.0        ;# Movement speed toward leader (m/s)
set val(move_threshold) 50.0   ;# Distance threshold to trigger movement (meters)
set val(metrics_file) "stage4_swarm_metrics.log"

# ======================================================================
# Main Program
# ======================================================================
global defaultRNG; $defaultRNG seed 0.0

set ns_ [new Simulator]
set tracefd [open $val(tr) w]; $ns_ trace-all $tracefd

# Open metrics log file
set metrics_fd [open $val(metrics_file) w]
puts $metrics_fd "# Stage 4 Swarm Coordination Metrics Log"
puts $metrics_fd "# Format: METRIC time=<t> node=<n> leader=<l> neighbors=<c> distance=<d> state=<s>"
puts $metrics_fd "# Additional events: SWARM_NEIGHBORS, SWARM_ELECTION, SWARM_LEADER_CHANGE, SWARM_HEARTBEAT, SWARM_MEMBER_UPDATE, SWARM_MOVE"
flush $metrics_fd

set topo [new Topography]; $topo load_flatgrid $val(x) $val(y)

set god_ [create-god $val(nn)]; $god_ off

set chan [new $val(chan)]

# ======================================================================
# NODE CREATION AND WIRELESS CONFIGURATION
# ======================================================================
$ns_ node-config -adhocRouting $val(rtg) \
                 -llType $val(ll) -macType $val(mac) -ifqType $val(ifq) \
                 -ifqLen $val(ifqlen) -antType $val(ant) -propType $val(prop) \
                 -phyType $val(netif) -channel $chan -topoInstance $topo \
                 -agentTrace ON -routerTrace ON -macTrace OFF

# Create 5 mobile nodes
for {set i 0} {$i < $val(nn)} {incr i} {
    set node_($i) [$ns_ node]
    $node_($i) set id_ $i; $node_($i) set address_ $i
}

# ======================================================================
# SWARM STATE DATA STRUCTURES (Tcl arrays)
# ======================================================================
# Node positions (updated from mobility)
array set swarm_x {}
array set swarm_y {}

# Swarm state per node
array set swarm_leader {}      ;# Current leader ID known by each node
array set swarm_neighbors {}   ;# Neighbor count for each node
array set swarm_state {}       ;# Coordination state: "member" or "leader"
array set swarm_last_hb {}     ;# Last heartbeat time received
array set swarm_last_move {}   ;# Last movement time

# Global swarm state
set swarm_current_leader -1
set swarm_prev_leader -1
set swarm_election_count 0
set swarm_leader_changes 0

# Initialize swarm state
for {set i 0} {$i < $val(nn)} {incr i} {
    set swarm_leader($i) -1
    set swarm_neighbors($i) 0
    set swarm_state($i) "member"
    set swarm_last_hb($i) 0.0
    set swarm_last_move($i) 0.0
}

# ======================================================================
# INITIAL NODE POSITIONS
# ======================================================================
$node_(0) set X_ 100.0; $node_(0) set Y_ 200.0; $node_(0) set Z_ 0.0
$node_(1) set X_ 200.0; $node_(1) set Y_ 250.0; $node_(1) set Z_ 0.0
$node_(2) set X_ 300.0; $node_(2) set Y_ 200.0; $node_(2) set Z_ 0.0
$node_(3) set X_ 400.0; $node_(3) set Y_ 250.0; $node_(3) set Z_ 0.0
$node_(4) set X_ 300.0; $node_(4) set Y_ 100.0; $node_(4) set Z_ 0.0

# Store initial positions
for {set i 0} {$i < $val(nn)} {incr i} {
    set swarm_x($i) [$node_($i) set X_]
    set swarm_y($i) [$node_($i) set Y_]
}

# Log initial positions to trace file
puts $tracefd "M 0.0 nn:$val(nn) x:$val(x) y:$val(y) rp:$val(rtg)"
puts $tracefd "M 0.0 prop:$val(prop) ant:$val(ant) mac:$val(mac) phy:$val(netif)"
for {set i 0} {$i < $val(nn)} {incr i} {
    puts $tracefd "M 0.0 node:$i x:[$node_($i) set X_] y:[$node_($i) set Y_] z:[$node_($i) set Z_]"
}

# ======================================================================
# MOBILITY PATTERNS (same as Stage 2/3 for consistency)
# ======================================================================
# Using setdest for controlled movement: $node setdest X Y speed
# Movement plan stays within 500x500 area

# Node 0 (source): Moves from left toward center-right
$ns_ at 2.0  "$node_(0) setdest 250.0 200.0 10.0"
$ns_ at 8.0  "$node_(0) setdest 400.0 150.0 8.0"
$ns_ at 15.0 "$node_(0) setdest 450.0 100.0 5.0"

# Node 1: Moves toward upper-right corner
$ns_ at 3.0  "$node_(1) setdest 350.0 350.0 12.0"
$ns_ at 10.0 "$node_(1) setdest 450.0 400.0 6.0"
$ns_ at 16.0 "$node_(1) setdest 480.0 450.0 3.0"

# Node 2: Moves toward lower-right
$ns_ at 4.0  "$node_(2) setdest 400.0 100.0 10.0"
$ns_ at 11.0 "$node_(2) setdest 450.0 50.0 7.0"
$ns_ at 17.0 "$node_(2) setdest 480.0 30.0 4.0"

# Node 3: Moves from far-right toward center
$ns_ at 5.0  "$node_(3) setdest 250.0 300.0 15.0"
$ns_ at 12.0 "$node_(3) setdest 150.0 350.0 10.0"
$ns_ at 18.0 "$node_(3) setdest 100.0 400.0 5.0"

# Node 4 (destination): Moves toward lower-left
$ns_ at 6.0  "$node_(4) setdest 200.0 50.0 12.0"
$ns_ at 13.0 "$node_(4) setdest 100.0 30.0 8.0"
$ns_ at 19.0 "$node_(4) setdest 50.0 20.0 3.0"

# ======================================================================
# TRAFFIC CONFIGURATION: APPLICATION TRAFFIC (Node 0 -> Node 4)
# ======================================================================
# Standard UDP/CBR on default port 0, packet size 512 bytes
set udp_app [new Agent/UDP]; $ns_ attach-agent $node_(0) $udp_app
set null_app [new Agent/Null]; $ns_ attach-agent $node_(4) $null_app
$ns_ connect $udp_app $null_app

set cbr_app [new Application/Traffic/CBR]
$cbr_app set packetSize_ 512; $cbr_app set interval_ 0.1; $cbr_app set maxpkts_ 20000
$cbr_app attach-agent $udp_app

# ======================================================================
# TRAFFIC CONFIGURATION: SWARM COORDINATION TRAFFIC (Stage 3 style)
# ======================================================================
# Each node periodically sends HELLO messages to ALL other nodes
# Using distinct port 9999 and small packet size (64 bytes)

# Create swarm UDP agents for each node
for {set i 0} {$i < $val(nn)} {incr i} {
    set swarm_udp_($i) [new Agent/UDP]
    $swarm_udp_($i) set sport_ $val(swarm_port)
    $swarm_udp_($i) set dport_ $val(swarm_port)
    $ns_ attach-agent $node_($i) $swarm_udp_($i)
    
    set swarm_null_($i) [new Agent/Null]
    $swarm_null_($i) set sport_ $val(swarm_port)
    $swarm_null_($i) set dport_ $val(swarm_port)
    $ns_ attach-agent $node_($i) $swarm_null_($i)
}

# Connect each node's swarm UDP to every other node's swarm Null (full mesh)
for {set i 0} {$i < $val(nn)} {incr i} {
    for {set j 0} {$j < $val(nn)} {incr j} {
        if {$i != $j} {
            $ns_ connect $swarm_udp_($i) $swarm_null_($j)
        }
    }
}

# Create CBR applications for swarm HELLO traffic
for {set i 0} {$i < $val(nn)} {incr i} {
    set swarm_cbr_($i) [new Application/Traffic/CBR]
    $swarm_cbr_($i) set packetSize_ $val(swarm_pktsize)
    $swarm_cbr_($i) set interval_ $val(swarm_interval)
    $swarm_cbr_($i) set maxpkts_ 10000
    $swarm_cbr_($i) attach-agent $swarm_udp_($i)
}

# ======================================================================
# SWARM COORDINATION PROCEDURES (Stage 4)
# ======================================================================

# Update node positions from NS-2 mobility
proc update_positions {} {
    global ns_ node_ val swarm_x swarm_y
    for {set i 0} {$i < $val(nn)} {incr i} {
        set swarm_x($i) [$node_($i) set X_]
        set swarm_y($i) [$node_($i) set Y_]
    }
}

# Calculate Euclidean distance between two nodes
proc distance {x1 y1 x2 y2} {
    set dx [expr {$x1 - $x2}]
    set dy [expr {$y1 - $y2}]
    return [expr {sqrt($dx*$dx + $dy*$dy)}]
}

# Neighbor discovery - find nodes within coordination radius
proc discover_neighbors {} {
    global ns_ node_ val swarm_x swarm_y swarm_neighbors metrics_fd
    update_positions
    
    for {set i 0} {$i < $val(nn)} {incr i} {
        set count 0
        for {set j 0} {$j < $val(nn)} {incr j} {
            if {$i != $j} {
                set d [distance $swarm_x($i) $swarm_y($i) $swarm_x($j) $swarm_y($j)]
                if {$d <= $val(coord_radius)} {
                    incr count
                }
            }
        }
        set swarm_neighbors($i) $count
        # Log neighbor discovery
        puts $metrics_fd "SWARM_NEIGHBORS time=[$ns_ now] node=$i neighbors=$count"
    }
    flush $metrics_fd
}

# Distributed leader election based on neighbor count + node ID tiebreaker
proc elect_leader {} {
    global ns_ val swarm_neighbors swarm_current_leader swarm_prev_leader \
           swarm_election_count swarm_leader_changes swarm_state metrics_fd node_
    
    incr swarm_election_count
    set swarm_prev_leader $swarm_current_leader
    
    # Find node with highest neighbor count, tie-break by highest node ID
    set best_node -1
    set best_score -1
    
    for {set i 0} {$i < $val(nn)} {incr i} {
        set score $swarm_neighbors($i)
        if {$score > $best_score || ($score == $best_score && $i > $best_node)} {
            set best_score $score
            set best_node $i
        }
    }
    
    set swarm_current_leader $best_node
    
    # Log election
    puts $metrics_fd "SWARM_ELECTION time=[$ns_ now] leader=$swarm_current_leader score=$best_score"
    
    # Check for leader change
    if {$swarm_current_leader != $swarm_prev_leader && $swarm_prev_leader != -1} {
        incr swarm_leader_changes
        puts $metrics_fd "SWARM_LEADER_CHANGE time=[$ns_ now] old=$swarm_prev_leader new=$swarm_current_leader"
    }
    
    # Update all nodes' leader knowledge and state
    for {set i 0} {$i < $val(nn)} {incr i} {
        set swarm_leader($i) $swarm_current_leader
        if {$i == $swarm_current_leader} {
            set swarm_state($i) "leader"
        } else {
            set swarm_state($i) "member"
        }
    }
    
    flush $metrics_fd
}

# Leader sends heartbeat
proc leader_heartbeat {} {
    global ns_ val swarm_current_leader swarm_leader swarm_last_hb metrics_fd
    
    if {$swarm_current_leader == -1} return
    
    # Leader broadcasts logical heartbeat
    puts $metrics_fd "SWARM_HEARTBEAT time=[$ns_ now] leader=$swarm_current_leader"
    
    # All members record receiving heartbeat
    for {set i 0} {$i < $val(nn)} {incr i} {
        if {$i != $swarm_current_leader} {
            set swarm_last_hb($i) [$ns_ now]
            puts $metrics_fd "SWARM_MEMBER_UPDATE time=[$ns_ now] node=$i leader=$swarm_current_leader"
        }
    }
    flush $metrics_fd
}

# Swarm coordinated movement - nodes move toward leader
proc swarm_move {} {
    global ns_ node_ val swarm_x swarm_y swarm_current_leader swarm_last_move metrics_fd
    
    if {$swarm_current_leader == -1} return
    
    update_positions
    
    set leader_x $swarm_x($swarm_current_leader)
    set leader_y $swarm_y($swarm_current_leader)
    
    for {set i 0} {$i < $val(nn)} {incr i} {
        if {$i == $swarm_current_leader} continue
        
        set dx [expr {$leader_x - $swarm_x($i)}]
        set dy [expr {$leader_y - $swarm_y($i)}]
        set dist [expr {sqrt($dx*$dx + $dy*$dy)}]
        
        if {$dist > $val(move_threshold)} {
            # Calculate new position moving toward leader
            set ratio [expr {$val(move_speed) * $val(move_interval) / $dist}]
            if {$ratio > 1.0} {set ratio 1.0}
            
            set new_x [expr {$swarm_x($i) + $dx * $ratio}]
            set new_y [expr {$swarm_y($i) + $dy * $ratio}]
            
            # Clamp to simulation boundaries
            if {$new_x < 0} {set new_x 0}
            if {$new_x > $val(x)} {set new_x $val(x)}
            if {$new_y < 0} {set new_y 0}
            if {$new_y > $val(y)} {set new_y $val(y)}
            
            # Use setdest for NS-2 compatible movement
            $ns_ at [$ns_ now] "$node_($i) setdest $new_x $new_y $val(move_speed)"
            
            puts $metrics_fd "SWARM_MOVE time=[$ns_ now] node=$i target_leader=$swarm_current_leader old_x=$swarm_x($i) old_y=$swarm_y($i) new_x=$new_x new_y=$new_y"
            set swarm_last_move($i) [$ns_ now]
        }
    }
    flush $metrics_fd
}

# Periodic metrics logging
proc log_metrics {} {
    global ns_ val swarm_x swarm_y swarm_current_leader swarm_neighbors swarm_state metrics_fd
    
    update_positions
    
    if {$swarm_current_leader != -1} {
        set leader_x $swarm_x($swarm_current_leader)
        set leader_y $swarm_y($swarm_current_leader)
    } else {
        set leader_x 0; set leader_y 0
    }
    
    for {set i 0} {$i < $val(nn)} {incr i} {
        set dist 0
        if {$swarm_current_leader != -1 && $i != $swarm_current_leader} {
            set dist [distance $swarm_x($i) $swarm_y($i) $leader_x $leader_y]
        }
        puts $metrics_fd "METRIC time=[$ns_ now] node=$i leader=$swarm_current_leader neighbors=$swarm_neighbors($i) distance=$dist state=$swarm_state($i)"
    }
    flush $metrics_fd
}

# ======================================================================
# SCHEDULE SWARM COORDINATION EVENTS
# ======================================================================
# Application traffic: Node 0 -> Node 4
$ns_ at 1.0    "$cbr_app start"
$ns_ at 19.0   "$cbr_app stop"

# Swarm coordination traffic (Stage 3 style): All nodes send periodic HELLOs
for {set i 0} {$i < $val(nn)} {incr i} {
    set stagger [expr {$i * 0.1}]
    $ns_ at [expr {$val(swarm_start) + $stagger}] "$swarm_cbr_($i) start"
    $ns_ at 19.0 "$swarm_cbr_($i) stop"
}

# Stage 4: Neighbor discovery every 1 second starting at 2.0s
for {set t 2.0} {$t < 19.0} {set t [expr {$t + $val(neighbor_interval)}]} {
    $ns_ at $t "discover_neighbors"
}

# Stage 4: Leader election every 3 seconds starting at 3.0s
for {set t 3.0} {$t < 19.0} {set t [expr {$t + $val(election_interval)}]} {
    $ns_ at $t "elect_leader"
}

# Stage 4: Leader heartbeat every 2 seconds starting at 4.0s
for {set t 4.0} {$t < 19.0} {set t [expr {$t + $val(heartbeat_interval)}]} {
    $ns_ at $t "leader_heartbeat"
}

# Stage 4: Swarm movement every 4 seconds starting at 5.0s
for {set t 5.0} {$t < 19.0} {set t [expr {$t + $val(move_interval)}]} {
    $ns_ at $t "swarm_move"
}

# Stage 4: Metrics logging every 2 seconds starting at 2.0s
for {set t 2.0} {$t < 19.0} {set t [expr {$t + 2.0}]} {
    $ns_ at $t "log_metrics"
}

# Simulation end
$ns_ at 19.5 "puts \"Simulation ending...\""
$ns_ at 20.0 "finish"

# ======================================================================
# Finish Procedure
# ======================================================================
proc finish {} {
    global ns_ tracefd val metrics_fd swarm_election_count swarm_leader_changes
    puts "Flushing trace..."
    $ns_ flush-trace; flush $tracefd; close $tracefd
    puts $metrics_fd "# Simulation completed"
    puts $metrics_fd "# Total elections: $swarm_election_count"
    puts $metrics_fd "# Total leader changes: $swarm_leader_changes"
    flush $metrics_fd
    close $metrics_fd
    puts "Stage 4: Distributed Swarm Coordination Simulation completed successfully!"
    puts "Trace file: $val(tr)"
    puts "Metrics file: $val(metrics_file)"
    exit 0
}

puts "Starting Stage 4: Distributed Swarm Coordination Simulation..."
puts "Topology: 5 mobile wireless nodes with AODV routing"
puts "Application Traffic: Node 0 -> Node 4 (UDP/CBR, 512 bytes, 0.1s interval, port 0)"
puts "Swarm Coordination: Neighbor discovery, leader election, heartbeat, coordinated movement"
puts "Duration: 20 seconds with dynamic mobility"
puts ""
$ns_ run
