onerror {resume}
quietly WaveActivateNextPane {} 0
add wave -noupdate -label CLOCK_50 -radix binary /testbench/CLOCK_50
add wave -noupdate -label resetn -radix binary /testbench/resetn
add wave -noupdate -label valid_in -radix binary /testbench/valid_in
add wave -noupdate -label valid_out -radix binary /testbench/valid_out
add wave -noupdate -divider nbody_core
add wave -noupdate -label state -radix unsigned /testbench/U1/state
add wave -noupdate -label counter_i -radix unsigned /testbench/U1/counter_i
add wave -noupdate -label counter_j -radix unsigned /testbench/U1/counter_j
add wave -noupdate -label pe_valid -radix binary /testbench/U1/pe_valid
add wave -noupdate -label pe_valid_out -radix binary /testbench/U1/pe_valid_out
add wave -noupdate -label recv_j -radix unsigned /testbench/U1/recv_j
add wave -noupdate -label first -radix binary /testbench/U1/first
add wave -noupdate -label last -radix binary /testbench/U1/last
add wave -noupdate -label grp -radix unsigned /testbench/U1/grp
add wave -noupdate -label grp_d -radix unsigned /testbench/U1/grp_d
add wave -noupdate -label grp_d2 -radix unsigned /testbench/U1/grp_d2
add wave -noupdate -label grp_done_d -radix binary /testbench/U1/grp_done_d
add wave -noupdate -label integ_valid_out -radix binary /testbench/U1/integ_valid_out
add wave -noupdate -label ax_sum -radix decimal /testbench/U1/ax_sum
add wave -noupdate -label ay_sum -radix decimal /testbench/U1/ay_sum
TreeUpdate [SetDefaultTree]
WaveRestoreCursors
configure wave -namecolwidth 150
configure wave -valuecolwidth 100
configure wave -justifyvalue left
update
WaveRestoreZoom {0 ns} {2000 ns}
