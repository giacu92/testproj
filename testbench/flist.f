# files.f - Verilator file list

# commands for Verilator
# verilator -Wall --cc --exe --build --trace --timing -f testbench/flist.f

-Wall
--cc
--exe
--build
--trace
--timing
--trace-fst
--top-module top

# Disable non-critical warnings
-Wno-UNUSEDSIGNAL
-Wno-UNUSEDPARAM
-Wno-PROCASSINIT
-Wno-DECLFILENAME
-Wno-TIMESCALEMOD
-Wno-PINCONNECTEMPTY
-Wno-IMPORTSTAR
//-Wno-WIDTHEXPAND
-Wno-WIDTHTRUNC
-Wno-GENUNNAMED
//-Wno-CASEINCOMPLETE
-Wno-UNDRIVEN


# Include subdirectories
+incdir+../src
+incdir+../src/pkg
+incdir+../src/sub/taxi/src/axis/rtl

# Define macros
//+define+VERILATOR

#Source files
../src/pkg/bus_pkg.sv
../src/sub/taxi/src/axis/rtl/taxi_axis_if.sv
../src/sub/taxi/src/lss/rtl/taxi_i2c_master.sv
../src/i2c_rw_16bit_fsm.sv
../src/ina226_cntrl.sv
../src/top.sv

# C++ testbench driver
sim_main.cpp