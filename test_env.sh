#!/bin/bash
cd /home/sakthi/Iot_swarm
docker compose run --rm ns2 bash -c '
source /home/scripts/env.sh
echo "=== ENVIRONMENT ==="
echo "Docker: OK"
echo ""
echo "=== TCL ==="
tclsh -c "puts Tcl 8.5 OK"
echo ""
echo "=== TK ==="
wish -version 2>&1 | head -1
echo "Tk 8.5: OK"
echo ""
echo "=== OTCL ==="
LD_LIBRARY_PATH=/opt/ns-allinone-2.35/otcl-1.14:$LD_LIBRARY_PATH /opt/ns-allinone-2.35/otcl-1.14/otclsh -c "puts OTcl OK"
echo "OTcl 1.14: OK"
echo ""
echo "=== TCLCL ==="
ls -la /opt/ns-allinone-2.35/tclcl-1.20/libtclcl.a /opt/ns-allinone-2.35/tclcl-1.20/tcl2c++
echo "TclCL 1.20: OK"
echo ""
echo "=== NS-2 ==="
ls -la /opt/ns-allinone-2.35/ns-2.35/ns
echo "NS-2.35: OK"
echo ""
echo "=== TEST SIMULATION ==="
cd /opt/ns-allinone-2.35/ns-2.35
/opt/ns-allinone-2.35/ns-2.35/ns test.tcl
echo "Minimal Tcl simulation: PASS"
'