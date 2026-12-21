# ============================================================================
# PROCESSOR_PIPELINE.sdc - Synopsys Design Constraints for RISC-V Pipeline
# ============================================================================
# Target clock for Altera DE2 / Cyclone II FPGA Board:
# 50 MHz Clock -> Period = 20.000 ns (Duty cycle 50%: 0.000 to 10.000 ns)
# Supports both DE2_TOP_RISC_V (CLOCK_50) and PROCESSOR_PIPELINE (clock)
# ============================================================================

if { [get_collection_size [get_ports -nowarn {CLOCK_50}]] > 0 } {
    create_clock -name {CLOCK_50} -period 20.000 -waveform { 0.000 10.000 } [get_ports {CLOCK_50}]
}

if { [get_collection_size [get_ports -nowarn {clock}]] > 0 } {
    create_clock -name {clock} -period 20.000 -waveform { 0.000 10.000 } [get_ports {clock}]
}

# Automatically derive clock uncertainties
derive_clock_uncertainty
