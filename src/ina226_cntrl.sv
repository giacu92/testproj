`timescale 1ns / 1ps 

module ina226_cntrl #
(
	parameter logic [15:0]	CAL_REG		= 16'h2800		// Calibration register value = 0.00512/(10uA * 50mOhm) = 0x2800
)
(
	input  logic	clk_i,
	input  logic	rstn_i,

	// Signal from master controller to start operation
	input  logic		run_i,			// 0: idle, 1: run loop
	output logic [15:0]	curr_data_o,	// Current data output
	output logic [15:0]	volt_data_o,	// Voltage data output

	// I2C FSM control inputs
	output logic		start_fsm_o,	// Start signal to I2C FSM
	output logic		rw_fsm_o,		// 0: write, 1: read
	output logic [7:0]	reg_addr_o,		// Register address to read/write
	
	input  logic [15:0]	reg_rd_data_i,	// Data read from register
	output logic [15:0]	reg_wr_data_o,	// Data to write to register
	input  logic		fsm_busy_i		// Busy signal from I2C FSM
);

// Internal signal
logic i_sample_curr;
logic i_sample_volt;

// State machine type and signals
typedef enum logic [2:0] {
	S_IDLE,
	S_SEND_CONFIG,
	S_WAIT_CONFIG,
	S_SET_HS_MODE,
	S_READ_CURR,
	S_WAIT_CURR,
	S_READ_VOLT,
	S_WAIT_VOL
} state_t;

state_t state_d, state_q;

// State register: Updates state_q on clock edge or resets to S_IDLE on reset.
always_ff @(posedge clk_i) begin
	if (!rstn_i) begin
		state_q <= S_IDLE;
	end else begin
		state_q <= state_d;
	end
end

// Next state logic: Determines the next state based on the current state and inputs.
always_comb begin
	// Defaults
	start_fsm_o		= 1'b0;
	rw_fsm_o		= 1'b1;			// 0: write, 1: read
	reg_addr_o		= INA226_REG_CONFIG;
	reg_wr_data_o	= 16'h0;
	i_sample_curr	= 1'b0;
	i_sample_volt	= 1'b0;
    state_d         = state_q;
	
	case (state_q)
		S_IDLE: begin
			if (run_i) begin
				state_d = S_SEND_CONFIG;
			end else begin
				state_d = S_IDLE;
			end
		end

		S_SEND_CONFIG: begin
			start_fsm_o		= 1'b1;
			rw_fsm_o		= 1'b0;			// 0: write, 1: read
			reg_addr_o		= INA226_REG_CALIB;
			reg_wr_data_o	= CAL_REG;
			
			state_d 		= S_WAIT_CONFIG;
		end

		S_WAIT_CONFIG: begin
			rw_fsm_o		= 1'b0;			// 0: write, 1: read
			reg_addr_o		= INA226_REG_CALIB;
			reg_wr_data_o	= CAL_REG;
			if (!fsm_busy_i) begin
				//state_d = S_SET_HS_MODE;	//Currently non implemented
				rw_fsm_o		= 1'b1;			// 0: write, 1: read
				state_d = S_READ_CURR;
			end 
		end

		S_SET_HS_MODE: begin

			if (!fsm_busy_i) begin
				if (run_i) begin
					state_d = S_READ_CURR;	
				end else begin
					state_d = S_IDLE;
				end
			end 
		end
		
		S_READ_CURR: begin
			start_fsm_o		= 1'b1;
			rw_fsm_o		= 1'b1;			// 0: write, 1: read
			reg_addr_o		= INA226_REG_CURRENT;

			if (!fsm_busy_i) begin
				state_d = S_WAIT_CURR;
			end
		end

		S_WAIT_CURR: begin
			rw_fsm_o		= 1'b1;			// 0: write, 1: read

			if (!fsm_busy_i) begin
				i_sample_curr	= 1'b1;
				if (run_i) begin
					state_d = S_READ_VOLT;
				end else begin
					state_d = S_IDLE;
				end
			end 
		end

		S_READ_VOLT: begin
			start_fsm_o		= 1'b1;
			rw_fsm_o		= 1'b1;			// 0: write, 1: read
			reg_addr_o		= INA226_REG_BUS_VOLT;

			if (!fsm_busy_i) begin
				if (!run_i) begin
					state_d = S_IDLE;
				end
			end else begin
				state_d = S_WAIT_VOL;
			end
		end

		S_WAIT_VOL: begin
			rw_fsm_o		= 1'b1;			// 0: write, 1: read

			if (!fsm_busy_i) begin
				i_sample_volt	= 1'b1;
				if (run_i) begin
					//state_d = S_READ_CURR;
					state_d = S_IDLE;
				end else begin
					state_d = S_IDLE;
				end
			end 
		end
		
		default: begin
			state_d = S_IDLE;
		end

	endcase
end

// Output logic: Updates outputs based on internal signals.
always_ff @(posedge clk_i) begin
	if (!rstn_i) begin
		curr_data_o	<= 16'h0;
		volt_data_o	<= 16'h0;
	end else begin
		if (i_sample_curr) begin
			curr_data_o	<= reg_rd_data_i;
		end
		if (i_sample_volt) begin
			volt_data_o	<= reg_rd_data_i;
		end
	end
end

endmodule
