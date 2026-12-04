#!/usr/bin/env tclsh
# IoT Swarm Simulation - Stage 3: Basic Swarm Coordination
# 5 wireless IoT nodes with mobility, AODV routing, 802.11 MAC, TwoRayGround propagation
# UDP/CBR traffic from Node 0 to Node 4 (application traffic)
# PLUS periodic swarm coordination HELLO messages between all nodes
# Swarm traffic uses distinct port (9999) and smaller packet size (64 bytes)
# to distinguish from application traffic (port 0, 512 bytes)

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
set val(tr) "stage3_swarm_coordination.tr"

# Swarm coordination parameters
set val(swarm_port) 9999       ;# Distinct port for swarm HELLO traffic
set val(swarm_pktsize) 64      ;# Small packet size for HELLO messages (bytes)
set val(swarm_interval) 1.0    ;# HELLO interval in seconds
set val(swarm_start) 2.0       ;# Start swarm coordination after 2 seconds

# ======================================================================
# Main Program
# ======================================================================
global defaultRNG; $defaultRNG seed 0.0

set ns_ [new Simulator]
set tracefd [open $val(tr) w]; $ns_ trace-all $tracefd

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
# INITIAL NODE POSITIONS
# ======================================================================
$node_(0) set X_ 100.0; $node_(0) set Y_ 200.0; $node_(0) set Z_ 0.0
$node_(1) set X_ 200.0; $node_(1) set Y_ 250.0; $node_(1) set Z_ 0.0
$node_(2) set X_ 300.0; $node_(2) set Y_ 200.0; $node_(2) set Z_ 0.0
$node_(3) set X_ 400.0; $node_(3) set Y_ 250.0; $node_(3) set Z_ 0.0
$node_(4) set X_ 300.0; $node_(4) set Y_ 100.0; $node_(4) set Z_ 0.0

# Log initial positions to trace file
puts $tracefd "M 0.0 nn:$val(nn) x:$val(x) y:$val(y) rp:$val(rtg)"
puts $tracefd "M 0.0 prop:$val(prop) ant:$val(ant) mac:$val(mac) phy:$val(netif)"
for {set i 0} {$i < $val(nn)} {incr i} {
    puts $tracefd "M 0.0 node:$i x:[$node_($i) set X_] y:[$node_($i) set Y_] z:[$node_($i) set Z_]"
}

# ======================================================================
# MOBILITY PATTERNS (same as Stage 2 for consistency)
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
# TRAFFIC CONFIGURATION: SWARM COORDINATION TRAFFIC
# ======================================================================
# Each node periodically sends HELLO messages to ALL other nodes
# Using distinct port 9999 and small packet size (64 bytes)
# This creates a mesh of swarm coordination traffic

# Create swarm UDP agents for each node
for {set i 0} {$i < $val(nn)} {incr i} {
    # Each node has a UDP agent for sending swarm HELLOs
    set swarm_udp_($i) [new Agent/UDP]
    $swarm_udp_($i) set sport_ $val(swarm_port)
    $swarm_udp_($i) set dport_ $val(swarm_port)
    $ns_ attach-agent $node_($i) $swarm_udp_($i)
    
    # Each node has a Null agent to receive swarm HELLOs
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
# SCHEDULE EVENTS
# ======================================================================
# Application traffic: Node 0 -> Node 4
$ns_ at 1.0    "$cbr_app start"
$ns_ at 19.0   "$cbr_app stop"

# Swarm coordination traffic: All nodes send periodic HELLOs
# Stagger start times slightly to avoid perfect synchronization
for {set i 0} {$i < $val(nn)} {incr i} {
    set stagger [expr {$i * 0.1}]
    $ns_ at [expr {$val(swarm_start) + $stagger}] "$swarm_cbr_($i) start"
    $ns_ at 19.0 "$swarm_cbr_($i) stop"
}

# Simulation end
$ns_ at 19.5 "puts \"Simulation ending...\""
$ns_ at 20.0 "finish"

# ======================================================================
# Finish Procedure
# ======================================================================
proc finish {} {
    global ns_ tracefd val
    puts "Flushing trace..."
    $ns_ flush-trace; flush $tracefd; close $tracefd
    puts "Stage 3: Basic Swarm Coordination Simulation completed successfully!"
    puts "Trace file: $val(tr)"
    exit 0
}

puts "Starting Stage 3: Basic Swarm Coordination Simulation..."
puts "Topology: 5 mobile wireless nodes with AODV routing"
puts "Application Traffic: Node 0 -> Node 4 (UDP/CBR, 512 bytes, 0.1s interval, port 0)"
puts "Swarm Coordination: All nodes -> All nodes (UDP/CBR, 64 bytes, 1.0s interval, port 9999)"
puts "Duration: 20 seconds with dynamic mobility"
puts "Mobility: All nodes move using setdest commands"
puts ""
$ns_ run
