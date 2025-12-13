`timescale 1ns / 1ps 

import bus_pkg::*;

module i2c_rw_16bit_fsm (
	input  wire			clk_i,
	input  wire			rstn_i,

	// Control interface
	input  wire			start_i,		// 0: idle,	 1: start transaction
	input  wire			rw_i,			// 0: write, 1: read

	input  wire [6:0]	slave_addr_i,
	input  wire [7:0]	reg_addr_i,
	input  wire	[15:0]	data_i,
	output logic [15:0]	data_o,
	output logic		busy_o,
	output logic		done_o,

	// AXI Stream command interface
	//output logic			s_axis_cmd_tvalid_o,
	//output logic [11:0]	s_axis_cmd_tdata_o,
	//input  wire			s_axis_cmd_tready_i,
	taxi_axis_if.src	s_axis_cmd,		// AXI Stream send command interface

	// AXI Stream data interface
	//output logic			s_axis_data_tvalid_o,
	//output logic [7:0]	s_axis_data_tdata_o,
	//output logic			s_axis_data_tlast_o,
	//input  wire			s_axis_data_tready_i,
	taxi_axis_if.src	s_axis_data,	// AXI Stream send interface

	// AXI Stream receive interface  
	//input  wire			m_axis_data_tvalid_i,
	//input  wire [7:0]		m_axis_data_tdata_i,
	//input  wire			m_axis_data_tlast_i,
	//output logic			m_axis_data_tready_o,
	taxi_axis_if.snk	m_axis_data,	// AXI Stream receive interface

	// Status from I2C master
	input  wire			i2c_busy_i
);

// Internal state machine type and signals
typedef enum logic [3:0] {
	STATE_IDLE          	= 4'h0, // Idle state, waiting for start signal
	STATE_SEND_CMD      	= 4'h1, // Send write command to I2C master
	STATE_SEND_REG_ADDR 	= 4'h2, // Send register address for write
	STATE_SEND_DATA_MSB 	= 4'h3, // Send MSB of data for write
	STATE_SEND_DATA_LSB 	= 4'h4, // Send LSB of data for write
	STATE_WAIT_DONE     	= 4'h5, // Wait for I2C transaction to complete
	STATE_WRITE_CMD			= 4'h6, // Send write command for read operation (set register address)
	STATE_WRITE_CMD_WAIT	= 4'h7, // Wait for write command to be accepted
	STATE_WR_POINTER		= 4'h8, // Send register address for read operation
	STATE_READ_CMD1			= 4'h9, // Send read command to I2C master (first byte)
	STATE_READ_BYTE1		= 4'hA, // Receive first byte from I2C master
	STATE_READ_CMD2			= 4'hB, // Send read command to I2C master (second byte)
	STATE_READ_BYTE2		= 4'hC
} state_t;

state_t state_q, state_d;
logic [7:0] i_rx_byte1_q, i_rx_byte1_d;  
logic [7:0] i_rx_byte2_q, i_rx_byte2_d;  
logic [7:0] i_reg_addr;

// State register
always_ff @(posedge clk_i) begin
	if (!rstn_i) begin
		state_q <= STATE_IDLE;
		i_rx_byte1_q <= 8'h0;  
		i_rx_byte2_q <= 8'h0;  
	end else begin
		state_q <= state_d;
		i_rx_byte1_q <= i_rx_byte1_d;  
		i_rx_byte2_q <= i_rx_byte2_d; 
	end
end

always_comb begin
	// Default outputs
	state_d = state_q;
	busy_o = (state_q != STATE_IDLE);
	done_o = 1'b0; 

	i_rx_byte1_d = i_rx_byte1_q;
	i_rx_byte2_d = i_rx_byte2_q;

	s_axis_cmd.tvalid	= 1'b0;
	s_axis_cmd.tdata	= 12'h0;

	s_axis_data.tvalid = 1'b0;
	s_axis_data.tdata  = 8'h0;
	s_axis_data.tlast  = 1'b0;

	m_axis_data.tready = 1'b0;

	case (state_q)
		STATE_IDLE: begin
			if (start_i) begin
				if (s_axis_cmd.tready) begin
					if (rw_i == 1'b0) begin
						// Write operation
						state_d = STATE_SEND_CMD;
					end else begin
						// Read operation
						state_d = STATE_WRITE_CMD;
					end
				end
			end
		end

		// Write operation states
		STATE_SEND_CMD: begin
			s_axis_cmd.tvalid = 1'b1;
			s_axis_cmd.tdata  = CMD_WRITE_MULTI | {5'b0, slave_addr_i} | CMD_START | CMD_STOP;

			if (s_axis_cmd.tready) begin
				state_d = STATE_SEND_REG_ADDR;
			end
		end

		STATE_SEND_REG_ADDR: begin
			s_axis_data.tvalid = 1'b1;
			s_axis_data.tdata  = reg_addr_i;
			s_axis_data.tlast  = 1'b0;

			if (s_axis_data.tready) begin
				state_d = STATE_SEND_DATA_MSB;
			end
		end

		STATE_SEND_DATA_MSB: begin
			s_axis_data.tvalid = 1'b1;
			s_axis_data.tdata  = data_i[15:8];
			s_axis_data.tlast  = 1'b0;

			if (s_axis_data.tready) begin
				state_d = STATE_SEND_DATA_LSB;
			end
		end

		STATE_SEND_DATA_LSB: begin
			s_axis_data.tvalid = 1'b1;
			s_axis_data.tdata  = data_i[7:0];
			s_axis_data.tlast  = 1'b1;

			if (s_axis_data.tready) begin
				state_d = STATE_WAIT_DONE;
			end
		end

		// Read operation states
		STATE_WRITE_CMD: begin
			s_axis_cmd.tvalid = 1'b1;
			s_axis_cmd.tdata = CMD_WRITE | {5'b0, slave_addr_i} | CMD_START;
			state_d = STATE_WRITE_CMD_WAIT;
		end

		STATE_WRITE_CMD_WAIT: begin
			if (s_axis_data.tready) begin
				state_d = STATE_WR_POINTER;
			end
		end

		STATE_WR_POINTER: begin
			s_axis_data.tvalid = 1'b1;
			s_axis_data.tdata = i_reg_addr;
			s_axis_data.tlast = 1'b1;
			  
			if (!i2c_busy_i) begin
				state_d = STATE_READ_CMD1;
			end
		end

		STATE_READ_CMD1: begin
			s_axis_cmd.tvalid = 1'b1;
			s_axis_cmd.tdata = CMD_READ | {5'b0, slave_addr_i} | CMD_START;
			  
			if (s_axis_cmd.tready) begin
				state_d = STATE_READ_BYTE1;
			end
		end

		STATE_READ_BYTE1: begin
			m_axis_data.tready = 1'b1;
			  
			if (m_axis_data.tvalid) begin
				i_rx_byte1_d = m_axis_data.tdata;
				state_d = STATE_READ_CMD2;
			end
		end

		STATE_READ_CMD2: begin
			s_axis_cmd.tvalid = 1'b1;
			s_axis_cmd.tdata = CMD_READ | {5'b0, slave_addr_i} | CMD_STOP;
			  
			if (s_axis_cmd.tready) begin
				state_d = STATE_READ_BYTE2;
			end
		end

		STATE_READ_BYTE2: begin
			m_axis_data.tready = 1'b1;
			  
			if (m_axis_data.tvalid) begin
				i_rx_byte2_d = m_axis_data.tdata;
				state_d = STATE_WAIT_DONE;
			end
		end

		STATE_WAIT_DONE: begin
			if (!i2c_busy_i) begin
				done_o = 1'b1;
				state_d = STATE_IDLE;
			end
		end

		default : begin
			state_d = STATE_IDLE;
		end
	endcase
end

always_ff @(posedge clk_i) begin
	if (!rstn_i) begin
		i_reg_addr <= 8'h0;
	end else begin
		if (state_q == STATE_IDLE && start_i && rw_i) begin
			i_reg_addr <= reg_addr_i;
		end
	end
end

// Assign output data
assign data_o = {i_rx_byte1_q, i_rx_byte2_q};

assign s_axis_cmd.tkeep = 0;
assign s_axis_cmd.tstrb = 0;
assign s_axis_cmd.tid = 0;
assign s_axis_cmd.tdest = 0;
assign s_axis_cmd.tuser = 0;
assign s_axis_cmd.tlast = 0;

assign s_axis_data.tkeep = 0;
assign s_axis_data.tstrb = 0;
assign s_axis_data.tid = 0;
assign s_axis_data.tdest = 0;
assign s_axis_data.tuser = 0;

endmodule
