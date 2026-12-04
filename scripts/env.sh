#!/bin/bash
# NS-2.35 Environment Setup Script
# Source this script to set up the NS-2.35 environment

export NS2_DIR=/opt/ns-allinone-2.35
export TCL_DIR=$NS2_DIR/tcl8.5.10
export TK_DIR=$NS2_DIR/tk8.5.10
export OTCL_DIR=$NS2_DIR/otcl-1.14
export TCLCL_DIR=$NS2_DIR/tclcl-1.20
export NS_DIR=$NS2_DIR/ns-2.35
export NAM_DIR=$NS2_DIR/nam-1.15

# Add bin directories to PATH
export PATH=$TCL_DIR/bin:$OTCL_DIR/bin:$TCLCL_DIR/bin:$NS_DIR:$NAM_DIR:$PATH

# Add library directories to LD_LIBRARY_PATH
export LD_LIBRARY_PATH=$TCL_DIR/lib:$TK_DIR/lib:$OTCL_DIR:$TCLCL_DIR:$LD_LIBRARY_PATH

# Tcl/Tk library paths
export TCL_LIBRARY=$TCL_DIR/lib/tcl8.5
export TK_LIBRARY=$TK_DIR/lib/tk8.5

echo "NS-2.35 environment loaded:"
echo "  Tcl: $TCL_DIR"
echo "  Tk: $TK_DIR"
echo "  OTcl: $OTCL_DIR"
echo "  TclCL: $TCLCL_DIR"
echo "  NS-2: $NS_DIR"
echo "  NAM: $NAM_DIR"
echo ""
echo "Run 'ns' to start NS-2 simulator"
echo "Run 'nam' to start Network Animator"