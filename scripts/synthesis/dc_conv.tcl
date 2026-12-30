set DESIGN conv_top
set CLK_PERIOD 3.5
set TAG ${DESIGN}
set SAIF_INST tb_conv/dut
# Run with dc_shell from a fresh directory outside the repository.
set root [file normalize [file join [file dirname [info script]] ../..]]
set rtl [file join $root rtl conventional]
foreach var {CIM_TARGET_DB CIM_DRIVER_CELL} {
    if {![info exists ::env($var)] || $::env($var) eq ""} {
        error "Missing environment variable $var"
    }
}
set db [file normalize $::env(CIM_TARGET_DB)]
if {![file isfile $db]} { error "Target library unavailable" }
set_app_var search_path [list $rtl [file dirname $db] .]
set_app_var target_library [list $db]
set_app_var link_library [list * $db]
file mkdir work
define_design_lib WORK -path ./work

analyze -format verilog [list conv_top.v conv_weight_memory.v conv_mac.v \
                              conv_controller.v conv_out_reg.v]

elaborate $DESIGN
current_design $DESIGN
link
uniquify

create_clock -name clk -period $CLK_PERIOD [get_ports clk]
set_clock_uncertainty 0.05 [get_clocks clk]
set_input_delay  0.2 -clock clk [remove_from_collection [all_inputs] [get_ports clk]]
set_output_delay 0.2 -clock clk [all_outputs]
set_load 0.02 [all_outputs]
set_driving_cell -lib_cell $::env(CIM_DRIVER_CELL) [remove_from_collection [all_inputs] [get_ports clk]]
set_false_path -from [get_ports rst_n]

compile_ultra

file mkdir reports
report_area        -hierarchy                   > reports/${TAG}_area.rpt
report_timing      -max_paths 5 -delay_type max > reports/${TAG}_timing.rpt
report_qor                                      > reports/${TAG}_qor.rpt
report_constraint  -all_violators               > reports/${TAG}_viol.rpt
report_reference                                > reports/${TAG}_cells.rpt

# Optional activity. Validate clock rate and annotation coverage separately.
if {[info exists ::env(CIM_SAIF)] && $::env(CIM_SAIF) ne ""} {
    set SAIF_FILE [file normalize $::env(CIM_SAIF)]
    if {![file isfile $SAIF_FILE]} { error "Activity file unavailable" }
    reset_switching_activity
    read_saif -input $SAIF_FILE -instance $SAIF_INST -auto_map_names
    report_power -hierarchy > reports/${TAG}_power.rpt
}
exit
