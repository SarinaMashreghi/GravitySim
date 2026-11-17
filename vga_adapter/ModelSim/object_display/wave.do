onerror {resume}
quietly WaveActivateNextPane {} 0
# show the FSM state by name
radix define draw_state {
    2'd0 "IDLE",
    2'd1 "ERASE",
    2'd2 "DRAW",
    -default unsigned
}
add wave -noupdate -label CLOCK_50 -radix binary /testbench/CLOCK_50
add wave -noupdate -label resetn -radix binary /testbench/resetn
add wave -noupdate -label update -radix binary /testbench/update
add wave -noupdate -divider FSM
add wave -noupdate -label state -radix draw_state /testbench/U1/state
add wave -noupdate -label obj -radix unsigned /testbench/U1/obj
add wave -noupdate -label XC -radix unsigned /testbench/U1/XC
add wave -noupdate -label YC -radix unsigned /testbench/U1/YC
add wave -noupdate -divider {to vga_adapter}
add wave -noupdate -label write -radix binary /testbench/U1/write
add wave -noupdate -label px -radix decimal /testbench/U1/px
add wave -noupdate -label py -radix decimal /testbench/U1/py
add wave -noupdate -label color -radix binary /testbench/U1/sc
add wave -noupdate -divider {current body}
add wave -noupdate -label sx -radix unsigned /testbench/U1/sx
add wave -noupdate -label sy -radix unsigned /testbench/U1/sy
add wave -noupdate -label sr -radix unsigned /testbench/U1/sr
TreeUpdate [SetDefaultTree]
WaveRestoreCursors {{Cursor 1} {10000 ps} 0}
quietly wave cursor active 1
configure wave -namecolwidth 80
configure wave -valuecolwidth 60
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
WaveRestoreZoom {0 ps} {1300 ns}
