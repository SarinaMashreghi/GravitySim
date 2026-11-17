onerror {resume}
quietly WaveActivateNextPane {} 0
add wave -noupdate -label CLOCK_50 -radix binary /testbench/CLOCK_50
add wave -noupdate -label resetn -radix binary /testbench/resetn
add wave -noupdate -label valid_in -radix binary /testbench/valid_in
add wave -noupdate -label valid_out -radix binary /testbench/valid_out
add wave -noupdate -label dx /testbench/dx
add wave -noupdate -label dy /testbench/dy
add wave -noupdate -divider force_pe
add wave -noupdate -label r2_px -radix unsigned /testbench/U1/r2_px
add wave -noupdate -label r2_addr -radix unsigned /testbench/U1/r2_addr
add wave -noupdate -label inv_r3 -radix unsigned /testbench/U1/inv_r3
add wave -noupdate -divider real
add wave -noupdate -label ax_r /testbench/ax_r
add wave -noupdate -label ay_r /testbench/ay_r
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
WaveRestoreZoom {0 ps} {160 ns}
