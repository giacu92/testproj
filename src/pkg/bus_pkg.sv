`timescale 1ns / 1ps 

package bus_pkg;

	localparam logic [6:0] INA226_SLAVE_ADDR		= 7'h40;  // Configuration Register

	localparam logic [7:0] INA226_REG_CONFIG		= 8'h00;  // Configuration Register
	localparam logic [7:0] INA226_REG_SHUNT_VOLT	= 8'h01;  // Shunt Voltage Register
	localparam logic [7:0] INA226_REG_BUS_VOLT		= 8'h02;  // Bus Voltage Register
	localparam logic [7:0] INA226_REG_POWER			= 8'h03;  // Power Register
	localparam logic [7:0] INA226_REG_CURRENT		= 8'h04;  // Current Register
	localparam logic [7:0] INA226_REG_CALIB			= 8'h05;  // Calibration Register
	localparam logic [7:0] INA226_REG_MASK_ENABLE	= 8'h06;  // Mask/Enable Register
	localparam logic [7:0] INA226_REG_ALERT_LIMIT	= 8'h07;  // Alert Limit Register
	localparam logic [7:0] INA226_REG_MANUFACTURER	= 8'hFE;  // Manufacturer ID Register
	localparam logic [7:0] INA226_REG_DIE_ID		= 8'hFF;  // Die ID Register

	// Command bit definitions
	localparam logic [11:0] CMD_START       = (12'h1 << 7);
	localparam logic [11:0] CMD_READ        = (12'h1 << 8);
	localparam logic [11:0] CMD_WRITE       = (12'h1 << 9);
	localparam logic [11:0] CMD_WRITE_MULTI = (12'h1 << 10);
	localparam logic [11:0] CMD_STOP        = (12'h1 << 11);

	typedef struct packed {
		logic [6:0]	slave_addr;
		logic 		start_cond;
		logic 		read;
		logic		write_single;
		logic		write_multiple;
		logic 		stop_cond;
	} ina226_bus_t;

	typedef struct packed {
		logic [6:0]		slave_addr;
		logic [7:0]		reg_addr;
		logic [15:0]	reg_wr_data;
		logic [15:0]	reg_rd_data;
		logic			ready;
	} ina226_cmd_bus_t;

endpackage: bus_pkg
