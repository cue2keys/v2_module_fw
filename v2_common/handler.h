#pragma once

#include "ch32fun.h"
#include "module_reader.h"
#include <stdio.h>

#define SDA_PIN PC1
#define SCL_PIN PC2

void print_i2c_registers(uint8_t start, uint8_t length);
void update_i2c_register(Module_v2_Register_enum_t addr, uint8_t value);
void data_handler(void);
void start_handling(uint8_t pull_up_pins[], size_t pull_up_pins_size, const uint8_t pull_down_pins[], size_t pull_down_pins_size, const uint8_t float_pins[], size_t float_pins_size, Module_v2_Type_enum_t module_type);