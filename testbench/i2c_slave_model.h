#ifndef I2C_SLAVE_MODEL_H
#define I2C_SLAVE_MODEL_H

#include <stdint.h>
#include <map>
#include <stdio.h>

class I2C_Slave {
private:
    // State machine states
    enum State {
        IDLE,
        ADDRESS,
        ACK_ADDRESS,
        REG_ADDR_HIGH,
        ACK_REG_HIGH,
        REG_ADDR_LOW,
        ACK_REG_LOW,
        WRITE_DATA_HIGH,
        ACK_DATA_HIGH,
        WRITE_DATA_LOW,
        ACK_DATA_LOW,
        READ_DATA_HIGH,
        READ_ACK_HIGH,
        READ_DATA_LOW,
        READ_ACK_LOW
    };
    
    State state;
    uint8_t slave_addr;
    uint8_t current_addr;
    uint8_t bit_count;
    uint8_t rx_byte;
    uint8_t tx_byte;
    bool read_mode;
    uint8_t reg_addr_high;
    uint8_t reg_addr_low;
    uint16_t current_reg;
    
    // Memory - simula registri del dispositivo
    std::map<uint16_t, uint16_t> registers;
    
    // Previous SCL/SDA for edge detection
    uint8_t prev_scl;
    uint8_t prev_sda;
    
    // SDA output control
    bool sda_output_enable;
    uint8_t sda_output_value;
    
public:
    I2C_Slave(uint8_t addr) : 
        slave_addr(addr),
        state(IDLE),
        bit_count(0),
        rx_byte(0),
        tx_byte(0),
        read_mode(false),
        reg_addr_high(0),
        reg_addr_low(0),
        current_reg(0),
        prev_scl(1),
        prev_sda(1),
        sda_output_enable(false),
        sda_output_value(1)
    {
        // Initialize INA226 default registers
        registers[0x00] = 0x4127;  // Configuration
        registers[0x01] = 0x0000;  // Shunt Voltage
        registers[0x02] = 0x0000;  // Bus Voltage
        registers[0x03] = 0x0000;  // Power
        registers[0x04] = 0x0000;  // Current
        registers[0x05] = 0x0800;  // Calibration
        registers[0xFE] = 0x5449;  // Manufacturer ID
        registers[0xFF] = 0x2260;  // Die ID
    }
    
    // Set register value (for testing)
    void set_register(uint16_t addr, uint16_t value) {
        registers[addr] = value;
    }
    
    // Get register value (for verification)
    uint16_t get_register(uint16_t addr) {
        return registers[addr];
    }
    
    // Main evaluation function - call every simulation timestep
    void eval(uint8_t scl_in, uint8_t sda_in, uint8_t &sda_out) {
        // Default: release SDA (high-Z = 1)
        sda_output_enable = false;
        sda_output_value = 1;
        
        // Detect START condition: SDA falls while SCL high
        if (prev_scl && scl_in && prev_sda && !sda_in) {
            state = ADDRESS;
            bit_count = 0;
            rx_byte = 0;
            printf("[I2C Slave] START condition detected\n");
        }
        
        // Detect STOP condition: SDA rises while SCL high
        if (prev_scl && scl_in && !prev_sda && sda_in) {
            state = IDLE;
            printf("[I2C Slave] STOP condition detected\n");
        }
        
        // SCL rising edge - sample data
        if (!prev_scl && scl_in) {
            handle_scl_rising(sda_in);
        }
        
        // SCL falling edge - prepare data
        if (prev_scl && !scl_in) {
            handle_scl_falling();
        }
        
        // Output SDA if slave is driving it
        if (sda_output_enable) {
            sda_out = sda_output_value;
        } else {
            sda_out = 1;  // High-Z (pulled up)
        }
        
        prev_scl = scl_in;
        prev_sda = sda_in;
    }
    
private:
    void handle_scl_rising(uint8_t sda_in) {
        switch (state) {
            case ADDRESS:
                rx_byte = (rx_byte << 1) | sda_in;
                bit_count++;
                if (bit_count == 8) {
                    uint8_t addr = rx_byte >> 1;
                    read_mode = rx_byte & 0x01;
                    if (addr == slave_addr) {
                        printf("[I2C Slave] Address match: 0x%02X, %s mode\n", 
                               addr, read_mode ? "READ" : "WRITE");
                        state = ACK_ADDRESS;
                    } else {
                        state = IDLE;  // Not for us
                    }
                    bit_count = 0;
                }
                break;
                
            case REG_ADDR_HIGH:
                rx_byte = (rx_byte << 1) | sda_in;
                bit_count++;
                if (bit_count == 8) {
                    reg_addr_high = rx_byte;
                    printf("[I2C Slave] Register address high byte: 0x%02X\n", reg_addr_high);
                    state = ACK_REG_HIGH;
                    bit_count = 0;
                }
                break;
                
            case REG_ADDR_LOW:
                rx_byte = (rx_byte << 1) | sda_in;
                bit_count++;
                if (bit_count == 8) {
                    reg_addr_low = rx_byte;
                    current_reg = (reg_addr_high << 8) | reg_addr_low;
                    printf("[I2C Slave] Register address: 0x%04X\n", current_reg);
                    state = ACK_REG_LOW;
                    bit_count = 0;
                }
                break;
                
            case WRITE_DATA_HIGH:
                rx_byte = (rx_byte << 1) | sda_in;
                bit_count++;
                if (bit_count == 8) {
                    uint16_t value = registers[current_reg];
                    value = (value & 0x00FF) | (rx_byte << 8);
                    registers[current_reg] = value;
                    printf("[I2C Slave] Write data high byte: 0x%02X\n", rx_byte);
                    state = ACK_DATA_HIGH;
                    bit_count = 0;
                }
                break;
                
            case WRITE_DATA_LOW:
                rx_byte = (rx_byte << 1) | sda_in;
                bit_count++;
                if (bit_count == 8) {
                    uint16_t value = registers[current_reg];
                    value = (value & 0xFF00) | rx_byte;
                    registers[current_reg] = value;
                    printf("[I2C Slave] Write complete. Reg[0x%04X] = 0x%04X\n", 
                           current_reg, value);
                    state = ACK_DATA_LOW;
                    bit_count = 0;
                }
                break;
                
            case READ_ACK_HIGH:
            case READ_ACK_LOW:
                // Master sends ACK/NACK
                if (sda_in) {
                    printf("[I2C Slave] Master NACK - stopping read\n");
                    state = IDLE;
                } else {
                    if (state == READ_ACK_HIGH) {
                        state = READ_DATA_LOW;
                        bit_count = 0;
                    } else {
                        // Continue with next register (auto-increment)
                        current_reg++;
                        state = READ_DATA_HIGH;
                        bit_count = 0;
                    }
                }
                break;
        }
    }
    
    void handle_scl_falling() {
        switch (state) {
            case ACK_ADDRESS:
                sda_output_enable = true;
                sda_output_value = 0;  // ACK
                if (read_mode) {
                    state = READ_DATA_HIGH;
                    tx_byte = (registers[current_reg] >> 8) & 0xFF;
                    bit_count = 0;
                } else {
                    state = REG_ADDR_HIGH;
                }
                break;
                
            case ACK_REG_HIGH:
                sda_output_enable = true;
                sda_output_value = 0;  // ACK
                state = REG_ADDR_LOW;
                break;
                
            case ACK_REG_LOW:
                sda_output_enable = true;
                sda_output_value = 0;  // ACK
                state = WRITE_DATA_HIGH;
                break;
                
            case ACK_DATA_HIGH:
                sda_output_enable = true;
                sda_output_value = 0;  // ACK
                state = WRITE_DATA_LOW;
                break;
                
            case ACK_DATA_LOW:
                sda_output_enable = true;
                sda_output_value = 0;  // ACK
                state = IDLE;  // Or could continue for multi-byte write
                break;
                
            case READ_DATA_HIGH:
            case READ_DATA_LOW:
                // Send next bit
                if (bit_count < 8) {
                    if (state == READ_DATA_HIGH) {
                        tx_byte = (registers[current_reg] >> 8) & 0xFF;
                    } else {
                        tx_byte = registers[current_reg] & 0xFF;
                    }
                    sda_output_enable = true;
                    sda_output_value = (tx_byte >> (7 - bit_count)) & 0x01;
                    bit_count++;
                    
                    if (bit_count == 8) {
                        state = (state == READ_DATA_HIGH) ? READ_ACK_HIGH : READ_ACK_LOW;
                    }
                }
                break;
        }
    }
};

#endif // I2C_SLAVE_MODEL_H