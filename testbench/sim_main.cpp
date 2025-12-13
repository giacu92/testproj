#include "Vtop.h"
#include "verilated.h"
#include "verilated_fst_c.h"
#include "i2c_slave_model.h"
#include <stdio.h>

int main(int argc, char** argv) {
	// Initialize Verilator
	Verilated::commandArgs(argc, argv);
	Verilated::traceEverOn(true);
	
	// Create DUT instance
	Vtop* dut = new Vtop;
	
	// Create trace file
	VerilatedFstC* tfp = new VerilatedFstC;
	dut->trace(tfp, 99);
	tfp->open("dump.fst");
	
	// Initialize inputs
	dut->sys_clk_i = 0;
	dut->sys_rstn_i = 0;
	dut->run_i = 0;
	
	// Simulation parameters
	vluint64_t sim_time = 0;
	const vluint64_t clk_period = 10;  // 10ns = 100MHz
	const vluint64_t half_period = clk_period / 2;
	const vluint64_t sim_time_max = 100000;  // 100us simulation
	
	printf("========================================\n");
	printf("INA226 I2C Controller Simulation\n");
	printf("Clock: 100MHz, I2C: 100kHz\n");
	printf("========================================\n\n");
	
	// Hold reset for 100ns
	printf("[%6lu ps] Holding reset...\n", sim_time);
	while (sim_time < 100) {
		dut->sys_clk_i = (sim_time % clk_period) < half_period ? 0 : 1;
		dut->sys_rstn_i = 0;
		dut->eval();
		tfp->dump(sim_time);
		sim_time++;
	}
	
	// Release reset
	printf("[%6lu ps] Releasing reset\n", sim_time);
	dut->sys_rstn_i = 1;
	
	// Run simulation
	printf("[%6lu ps] Starting simulation...\n\n", sim_time);

		// Create I2C slave model (INA226 at address 0x40)
	I2C_Slave ina226_slave(0x40);

	// Enable VCD tracing for slave model
    ina226_slave.trace_open("slave_trace.vcd");
	
	// Set some test values in slave registers
	ina226_slave.set_register(0x02, 0x1234);  // Bus voltage
	ina226_slave.set_register(0x04, 0x5678);  // Current
	
	vluint64_t last_report = sim_time;

	uint8_t slave_sda_out = 1;
	
while (sim_time < sim_time_max && !Verilated::gotFinish()) {
	// Toggle clock
	if (sim_time % half_period == 0) {
		dut->sys_clk_i = !dut->sys_clk_i;
	}

	if (sim_time > 150 && sim_time < 50000) {
		// Start I2C transaction after reset
		dut->run_i = 1;
	} else {
		dut->run_i = 0;
	}
	
	// I2C pins default to high (pull-up)
	dut->scl_in = 1;
	//dut->sda_in = 1;
	
	// Evaluate DUT first to get master's output
	dut->eval();
	
	// Read what the MASTER is driving
	uint8_t master_scl = dut->scl_out;
	uint8_t master_sda = dut->sda_out;
	
	// Apply wired-AND logic for SCL and SDA
	// If master pulls low (outputs 0), the line is low
	uint8_t scl = master_scl ? 1 : 0;  // Master can pull low
	uint8_t sda = master_sda ? 1 : 0;  // Master can pull low
	
	// Run I2C slave model
	//ina226_slave.eval(scl, sda, slave_sda_out);
	if (sim_time % 10 == 0) {  // Solo ogni 10ns
		ina226_slave.eval(scl, sda, slave_sda_out, sim_time);
	}
	
	// Apply slave's SDA (wired-AND)
	if (slave_sda_out == 0) {
		sda = 0;  // Slave pulls SDA low
	}
	else {
		sda = 1;  
	}
	
	// Feed back the final bus state to DUT inputs
	dut->scl_in = scl;
	dut->sda_in = sda;
	
	// Final evaluation with actual bus state
	dut->eval();
	tfp->dump(sim_time);
	
	// Progress report every 10us
	if (sim_time - last_report >= 10000) {
		printf("[%6lu ns] Simulation running... (%.0f us)\n", 
			   sim_time, sim_time / 1000.0);
		last_report = sim_time;
	}
	
	sim_time++;
}
	
	printf("\n[%.0f ns] Simulation finished\n", sim_time/1000.0);
	
	// Cleanup
	dut->final();
	tfp->close();
	delete tfp;
	delete dut;
	
	printf("\n========================================\n");
	printf("Simulation Complete: %.1f us\n", sim_time / 1000.0);
	printf("Waveform: dump.fst\n");
	printf("View with: gtkwave dump.fst\n");
	printf("========================================\n");
	
	return 0;
}