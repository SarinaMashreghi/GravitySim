# stop any simulation that is currently running
quit -sim

# create the default "work" library
vlib work;

# compile the Verilog source code in the parent folder
vlog ../../utils.v
vlog ../../force_pe.v
vlog ../../force_accumulator.v
vlog ../../euler_integrator.v
vlog ../../nbody_core.v
vlog ../../wall_reflect.v
vlog ../../wall_bounce.v
# compile the Verilog code of the testbench
vlog testbench.v
# start the Simulator, including some libraries that may be needed
vsim work.testbench -voptargs=+acc -Lf 220model -Lf altera_mf_ver -Lf verilog
# advance the simulation the desired amount of time (the testbench stops itself when done)
run 20 ms
