set ns [new Simulator]

set n0 [$ns node]
set n1 [$ns node]

$ns duplex-link $n0 $n1 1Mb 10ms DropTail

$ns at 1.0 "finish"

proc finish {} {
    global ns
    puts "NS-2 simulation completed successfully"
    $ns halt
}

$ns run
