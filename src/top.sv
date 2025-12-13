`timescale 1ns / 1ps 

import bus_pkg::*;

module top #
(  
    //parameter logic		    SIM             = 1'b0,  
    parameter integer	    CLK_FREQ_HZ     = 100000000,	// 100 MHz di default  
    parameter integer	    I2C_FREQ_HZ     = 2000000,		// 100 kHz di default  
	parameter logic [6:0]	INA226_I2C_ADDR = INA226_SLAVE_ADDR
)  
(
	input	logic sys_clk_i,
	input	logic sys_rstn_i,

`ifdef VERILATOR	
	input	logic scl_in,
    output	logic scl_out,
    input	logic sda_in,
    output	logic sda_out,
	input	logic run_i,
`else
	inout	wire logic scl_pin,
	inout	wire logic sda_pin,

`endif
	
	output	logic 		tmds_clk_p_o,
	output	logic 		tmds_clk_n_o,
	output	logic [2:0]	tmds_data_p_o,	//[r,g,b]
	output	logic [2:0]	tmds_data_n_o
);

	// Internal signal
	logic i_scl_i, i_scl_o;
	logic i_sda_i, i_sda_o;

	logic [7:0] i_tp0_data_r/*synthesis syn_keep=1*/;
	logic [7:0] i_tp0_data_g/*synthesis syn_keep=1*/;
	logic [7:0] i_tp0_data_b/*synthesis syn_keep=1*/;

	logic i_i2c_busy;
	logic i_i2c_bus_control;
	logic i_i2c_bus_active;
	logic i_i2c_missed_ack;

    // INA226 wires
	logic	 [6:0]	i_ina226_slave_addr;
    logic    [7:0]	i_ina226_reg_addr;
	logic   [15:0]  i_ina226_data_in;
	logic   [15:0]	i_ina226_data_out;
	logic           i_ina226_busy;
	logic	        i_ina226_done;

    logic           i_i2c_cntrl_start;
    logic           i_i2c_cntrl_rw;

	taxi_axis_if #(.DATA_W(12), .KEEP_W(1)) i_s_axis_cmd();
	taxi_axis_if #(.DATA_W(8)) 				i_s_axis_tx();
	taxi_axis_if #(.DATA_W(8)) 				i_m_axis_rx();

	// Local parameters
	localparam [15:0] PRESCALE = (CLK_FREQ_HZ / (I2C_FREQ_HZ * 4));  


	// Instantiate submodules

	ina226_cntrl u_ina226_cntrl (
		.clk_i				(sys_clk_i),
		.rstn_i				(sys_rstn_i),

`ifdef VERILATOR
		.run_i				(run_i),				// 0: idle, 1: run loop
`else		
		.run_i				(1'b1),					// 0: idle, 1: run loop
`endif
		.curr_data_o		(),						// Current data output
		.volt_data_o		(),						// Voltage data output

		.start_fsm_o		(i_i2c_cntrl_start),
		.rw_fsm_o			(i_i2c_cntrl_rw),		// 0: write, 1: read
		.reg_addr_o			(i_ina226_reg_addr),
		
		.reg_rd_data_i		(i_ina226_data_out),
		.reg_wr_data_o		(i_ina226_data_in),
		.fsm_busy_i			(i_ina226_busy)
	);

	i2c_rw_16bit_fsm u_i2c_cntrl_fsm (
		.clk_i	(sys_clk_i),
		.rstn_i	(sys_rstn_i),

		.start_i	(i_i2c_cntrl_start),	// 0: idle,	 1: start transaction
		.rw_i		(i_i2c_cntrl_rw),       // 0: write, 1: read
		
        // From Main controller
		.slave_addr_i	(INA226_I2C_ADDR),
		.reg_addr_i		(i_ina226_reg_addr),
		.data_i			(i_ina226_data_in),
		.data_o			(i_ina226_data_out),
		.busy_o			(i_ina226_busy),
		.done_o			(i_ina226_done),

        // Towards I2C Master
		.s_axis_cmd		(i_s_axis_cmd),
		.s_axis_data	(i_s_axis_tx),
		.m_axis_data	(i_m_axis_rx),

		.i2c_busy_i		(i_i2c_busy)
	);

	taxi_i2c_master u_i2c_master (
		.clk	(sys_clk_i),
		.rst	(~sys_rstn_i),

		// I2C interface
		.scl_i	(i_scl_i),
		.scl_o	(i_scl_o),
		.sda_i	(i_sda_i),
		.sda_o	(i_sda_o),

		.s_axis_cmd	(i_s_axis_cmd),
    	.s_axis_tx	(i_s_axis_tx),
    	.m_axis_rx	(i_m_axis_rx),

		// Status
		.busy			(i_i2c_busy),
		.bus_control	(i_i2c_bus_control),
		.bus_active		(i_i2c_bus_active),
		.missed_ack		(i_i2c_missed_ack),

		// Configuration
		.prescale		(PRESCALE),
		.stop_on_idle	(1'b0)
	);

/*
	
	TMDS_rPLL u_tmds_rpll
	(
		.clkin     (I_clk     ),	//input clk 
		.clkout    (serial_clk),	//output clk 
		.lock      (pll_lock  )		//output lock
	);

	DVI_TX_Top DVI_TX_Top_inst
	(
		.I_rst_n       (hdmi4_rst_n   ),  //asynchronous reset, low active
		.I_serial_clk  (serial_clk    ),
		.I_rgb_clk     (pix_clk       ),  //pixel clock
		.I_rgb_vs		(	i_tp0_vs_in		),
		.I_rgb_hs		(	i_tp0_hs_in		),
		.I_rgb_de		(	i_tp0_de_in		),
		.I_rgb_r		(	i_tp0_data_r	),
		.I_rgb_g		(	i_tp0_data_g	),
		.I_rgb_b		(	i_tp0_data_b	),
		.O_tmds_clk_p 	(	tmds_clk_p_o 	),
		.O_tmds_clk_n 	(	tmds_clk_n_o	),
		.O_tmds_data_p	(	tmds_data_p_o	),  //{r,g,b}
		.O_tmds_data_n	(	tmds_data_n_o	)
	);

	// Output assignment
	assign out_data = processed_data;
*/

	// I2C pin Three-stating

`ifdef VERILATOR
	assign i_scl_i = scl_in;
	assign i_sda_i = sda_in;
	assign scl_out = i_scl_o;
	assign sda_out = i_sda_o;
`else
	assign i_scl_i = scl_pin;
	assign scl_pin = i_scl_o ? 1'bz : 1'b0;
	assign i_sda_i = sda_pin;
	assign sda_pin = i_sda_o ? 1'bz : 1'b0;
`endif

	assign tmds_clk_p_o	= 1'b0;
	assign tmds_clk_n_o	= 1'b0;
	assign tmds_data_p_o= 3'b0;
	assign tmds_data_n_o= 3'b0;


endmodule
