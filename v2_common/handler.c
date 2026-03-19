#include "handler.h"
#include "ch32fun.h"
#include "debug_print.h"
#include "i2c_slave.h"
#include "option_byte.h"
#include "uid.h"
#include <stdint.h>
#include <stdio.h>

#define I2C_RESISTER_SIZE 0x90
volatile uint8_t i2c_registers[I2C_RESISTER_SIZE] = {0x00};

uint8_t on_read_available = 0;
uint8_t on_read_reg       = 0;

uint8_t on_write_available = 0;
uint8_t on_write_reg       = 0;
uint8_t on_write_length    = 0;

void init_ch32v006() {
    SystemInit();
    funGpioInitAll();
}

void setup_i2c_registers(Module_v2_Type_enum_t module_type) {
    i2c_registers[Module_v2_Register_GET_TYPE] = module_type;
}

void reset_on_write() {
    on_write_available = 0;
    on_write_reg       = 0;
    on_write_length    = 0;
}

void on_write(uint8_t reg, uint8_t length) {
    if (reg + length > I2C_RESISTER_SIZE) {
        debug_printf("on_write: out of bounds reg=0x%02x length=%d\r\n", reg, length);
        return;
    }
    on_write_reg    = reg;
    on_write_length = length;
    on_write_available += 1;
}

void reset_on_read() {
    on_read_available = 0;
    on_read_reg       = 0;
}

void on_read(uint8_t reg) {
    if (reg >= I2C_RESISTER_SIZE) {
        debug_printf("on_read: out of bounds reg=0x%02x\r\n", reg);
        return;
    }
    on_read_reg = reg;
    on_read_available += 1;
}

void print_i2c_registers(uint8_t start, uint8_t length) {
    debug_print("I2C Registers: ");
    for (uint8_t i = start; i < start + length; i++) {
        debug_printf("0x%02x, ", i2c_registers[i]);
    }
    debug_print("\n");
}

void update_i2c_register(uint8_t addr, uint8_t value) {
    if (addr >= I2C_RESISTER_SIZE) {
        debug_printf("update_i2c_register: out of bounds reg=0x%02x\r\n", addr);
        return;
    }
    i2c_registers[addr] = value;
}

__attribute__((weak)) void init_custom(void) {}
__attribute__((weak)) void data_handler(void) {}

void startNormalMode(uint8_t pull_up_pins[], size_t pull_up_pins_size, const uint8_t pull_down_pins[], size_t pull_down_pins_size, const uint8_t float_pins[], size_t float_pins_size, Module_v2_Type_enum_t module_type) {
    debug_print("Starting Normal Mode...\n");

    // pull-up pins
    for (int i = 0; i < pull_up_pins_size; i++) {
        funPinMode(pull_up_pins[i], GPIO_CFGLR_IN_PUPD);
        funDigitalWrite(pull_up_pins[i], 1); // enable pull-up
    }

    // pull-down pins
    for (int i = 0; i < pull_down_pins_size; i++) {
        funPinMode(pull_down_pins[i], GPIO_CFGLR_IN_PUPD);
        funDigitalWrite(pull_down_pins[i], 0); // enable pull-down
    }
    // float pins
    for (int i = 0; i < float_pins_size; i++) {
        funPinMode(float_pins[i], GPIO_CFGLR_IN_FLOAT);
    }

    funPinMode(SDA_PIN, GPIO_CFGLR_OUT_10Mhz_AF_OD); // SDA
    funPinMode(SCL_PIN, GPIO_CFGLR_OUT_10Mhz_AF_OD); // SCL

    SetupI2CSlave(Module_v2_Consts_STATIC_I2C_ADDRESS, i2c_registers, sizeof(i2c_registers), on_write, on_read, false);

    uint16_t dynamic_address = get_option_byte_data();
    if (dynamic_address < Module_v2_Consts_MIN_DYNAMIC_ADDRESS || dynamic_address > Module_v2_Consts_MAX_DYNAMIC_ADDRESS) {
        debug_printf("use default address 0x%02x, original 0x%02x\n", Module_v2_Consts_DEFAULT_I2C_ADDRESS, dynamic_address);
        dynamic_address = Module_v2_Consts_DEFAULT_I2C_ADDRESS;
    }
    debug_printf("Dynamic Address: 0x%02x\n", dynamic_address);
    SetupSecondaryI2CSlave(dynamic_address, i2c_registers, sizeof(i2c_registers), on_write, on_read, false);

    setup_i2c_registers(module_type);

    // get uid
    for (uint8_t i = 0; i < 2; i++) {
        uint32_t uid_part = get_uid_part(i);
        debug_printf("UID Part %d: %08lx\n", i, (unsigned long)uid_part);

        // put in reverse order
        for (uint8_t j = 0; j < 4; j++) {
            i2c_registers[Module_v2_Register_GET_UID + i * 4 + j] = (uid_part >> ((3 - j) * 8)) & 0xFF;
        }
    }

    Delay_Ms(1);
    debug_print("Start!\n");

    while (1) {
        Delay_Us(1);

        if (on_write_available > 0) {
            if (on_write_reg == Module_v2_Register_CHANGE_ADDR && on_write_length > 0) {
                uint8_t address = i2c_registers[Module_v2_Register_CHANGE_ADDR];
                debug_printf("Address Change: 0x%02x\n", address);
                set_option_byte_data(address);
                SetupSecondaryI2CSlave(address, i2c_registers, sizeof(i2c_registers), on_write, on_read, false);
            }
            reset_on_write();
        }
        if (on_read_available > 0) {
            debug_printf("on_read: count=%d reg=0x%02x\r\n", on_read_available, on_read_reg);
            reset_on_read();
        }

        data_handler();
    }
}

void start_handling(uint8_t pull_up_pins[], size_t pull_up_pins_size, const uint8_t pull_down_pins[], size_t pull_down_pins_size, const uint8_t float_pins[], size_t float_pins_size, Module_v2_Type_enum_t module_type) {
    init_ch32v006();
    init_custom();
    startNormalMode(pull_up_pins, pull_up_pins_size, pull_down_pins, pull_down_pins_size, float_pins, float_pins_size, module_type);
}
