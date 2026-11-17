onerror {resume}
quietly WaveActivateNextPane {} 0
add wave -noupdate -label CLOCK_50 -radix binary /testbench/CLOCK_50
add wave -noupdate -label resetn -radix binary /testbench/resetn
add wave -noupdate -label clear -radix binary /testbench/clear
add wave -noupdate -label enable -radix binary /testbench/enable
add wave -noupdate -divider real
add wave -noupdate -label ax_in_r /testbench/ax_in_r
add wave -noupdate -label ay_in_r /testbench/ay_in_r
add wave -noupdate -label ax_sum_r /testbench/ax_sum_r
add wave -noupdate -label ay_sum_r /testbench/ay_sum_r
TreeUpdate [SetDefaultTree]
WaveRestoreCursors {{Cursor 1} {10000 ps} 0}
quietly wave cursor active 1
configure wave -namecolwidth 120
configure wave -valuecolwidth 100
configure wave -justifyvalue left
configure wave -signalnamewidth 0
configure wave -snapdistance 10
configure wave -datasetprefix 0
configure wave -rowmargin 4
configure wave -childrowmargin 2
configure wave -gridoffset 0
configure wave -gridperiod 1
configure wave -griddelta 40
configure wave -timeline 0
configure wave -timelineunits ns
update
WaveRestoreZoom {0 ps} {120 ns}
