#!/usr/bin/env tclsh
# IoT Swarm Simulation - Stage 1
# 5 wireless IoT nodes with AODV routing, 802.11 MAC, TwoRayGround propagation
# UDP/CBR traffic from Node 0 to Node 4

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

# Agent ports
Agent/Null set sport_ 0
Agent/Null set dport_ 0
Agent/CBR set sport_ 0
Agent/CBR set dport_ 0
Agent/TCPSink set sport_ 0
Agent/TCPSink set dport_ 0
Agent/TCP set sport_ 0
Agent/TCP set dport_ 0
Agent/TCP set packetSize_ 1460

# Queue settings
Queue/DropTail/PriQueue set Prefer_Routing_Protocols 1

# Antenna - unity gain, omni-directional
Antenna/OmniAntenna set X_ 0
Antenna/OmniAntenna set Y_ 0
Antenna/OmniAntenna set Z_ 1.5
Antenna/OmniAntenna set Gt_ 1.0
Antenna/OmniAntenna set Gr_ 1.0

# Wireless PHY - Lucent WaveLAN DSSS radio interface
Phy/WirelessPhy set CPThresh_ 10.0
Phy/WirelessPhy set CSThresh_ 1.559e-11
Phy/WirelessPhy set RXThresh_ 3.652e-10
Phy/WirelessPhy set Rb_ 2*1e6
Phy/WirelessPhy set Pt_ 0.28183815
Phy/WirelessPhy set freq_ 914e+6
Phy/WirelessPhy set L_ 1.0

# ======================================================================
# Simulation Parameters
# ======================================================================
set val(chan)       Channel/WirelessChannel
set val(prop)       Propagation/TwoRayGround
set val(netif)      Phy/WirelessPhy
set val(mac)        Mac/802_11
set val(ifq)        Queue/DropTail/PriQueue
set val(ll)         LL
set val(ant)        Antenna/OmniAntenna
set val(x)          500          ;# X dimension of topography
set val(y)          500          ;# Y dimension of topography
set val(ifqlen)     50           ;# max packet in ifq
set val(nn)         5            ;# number of nodes
set val(rtg)        AODV         ;# routing protocol
set val(stop)       10.0         ;# simulation time
set val(tr)         "/opt/ns-allinone-2.35/ns-2.35/iot_swarm.tr"  ;# trace file

# ======================================================================
# Main Program
# ======================================================================

# Initialize Global Variables
global defaultRNG
$defaultRNG seed 0.0

set ns_ [new Simulator]
set tracefd [open $val(tr) w]
$ns_ trace-all $tracefd

# Create topography
set topo [new Topography]
$topo load_flatgrid $val(x) $val(y)

# Create God (General Operations Director) for wireless
set god_ [create-god $val(nn)]
$god_ off

# Create wireless channel
set chan [new $val(chan)]

# Configure nodes
$ns_ node-config -adhocRouting $val(rtg) \
                 -llType $val(ll) \
                 -macType $val(mac) \
                 -ifqType $val(ifq) \
                 -ifqLen $val(ifqlen) \
                 -antType $val(ant) \
                 -propType $val(prop) \
                 -phyType $val(netif) \
                 -channel $chan \
                 -topoInstance $topo \
                 -agentTrace ON \
                 -routerTrace ON \
                 -macTrace OFF

# Create 5 nodes with fixed positions
for {set i 0} {$i < $val(nn)} {incr i} {
    set node_($i) [$ns_ node]
    $node_($i) set id_ $i
    $node_($i) set address_ $i
}

# Set fixed node positions (x, y, z)
# Topology:
# Node 0 (100,200)    Node 1 (200,250)    Node 2 (300,200)
#           \            |            /
#                 Node 4 (300,100)
#                    |
#                 Node 3 (400,250)

$node_(0) set X_ 100.0
$node_(0) set Y_ 200.0
$node_(0) set Z_ 0.0

$node_(1) set X_ 200.0
$node_(1) set Y_ 250.0
$node_(1) set Z_ 0.0

$node_(2) set X_ 300.0
$node_(2) set Y_ 200.0
$node_(2) set Z_ 0.0

$node_(3) set X_ 400.0
$node_(3) set Y_ 250.0
$node_(3) set Z_ 0.0

$node_(4) set X_ 300.0
$node_(4) set Y_ 100.0
$node_(4) set Z_ 0.0

# Log initial positions to trace file
puts $tracefd "M 0.0 nn:$val(nn) x:$val(x) y:$val(y) rp:$val(rtg)"
puts $tracefd "M 0.0 prop:$val(prop) ant:$val(ant) mac:$val(mac) phy:$val(netif)"
for {set i 0} {$i < $val(nn)} {incr i} {
    puts $tracefd "M 0.0 node:$i x:[$node_($i) set X_] y:[$node_($i) set Y_] z:[$node_($i) set Z_]"
}

# ======================================================================
# Traffic Configuration: UDP/CBR from Node 0 to Node 4
# ======================================================================
set udp [new Agent/UDP]
$ns_ attach-agent $node_(0) $udp

set null [new Agent/Null]
$ns_ attach-agent $node_(4) $null

$ns_ connect $udp $null

set cbr [new Application/Traffic/CBR]
$cbr set packetSize_ 512
$cbr set interval_ 0.1
$cbr set maxpkts_ 10000
$cbr attach-agent $udp

# Schedule events
$ns_ at 1.0 "$cbr start"
$ns_ at 9.0 "$cbr stop"
$ns_ at 9.5 "puts \"Simulation ending...\""
$ns_ at 10.0 "finish"

# ======================================================================
# Finish Procedure
# ======================================================================
proc finish {} {
    global ns_ tracefd val
    
    puts "Flushing trace..."
    $ns_ flush-trace
    flush $tracefd
    close $tracefd
    
    puts "IoT Swarm Simulation completed successfully!"
    puts "Trace file: $val(tr)"
    exit 0
}

puts "Starting IoT Swarm Simulation..."
puts "Topology: 5 wireless nodes with AODV routing"
puts "Traffic: Node 0 -> Node 4 (UDP/CBR, 512 bytes, 0.1s interval)"
puts "Duration: 10 seconds"
puts ""
$ns_ run