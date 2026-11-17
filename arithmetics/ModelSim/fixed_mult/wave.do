onerror {resume}
quietly WaveActivateNextPane {} 0
add wave -noupdate -label x -radix hexadecimal /testbench/x
add wave -noupdate -label y -radix hexadecimal /testbench/y
add wave -noupdate -label mult -radix hexadecimal /testbench/mult
add wave -noupdate -divider real
add wave -noupdate -label x_r /testbench/x_r
add wave -noupdate -label y_r /testbench/y_r
add wave -noupdate -label mult_r /testbench/mult_r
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
WaveRestoreZoom {0 ps} {60 ns}
