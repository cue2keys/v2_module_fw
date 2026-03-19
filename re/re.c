#include "ch32fun.h"
#include "debug_print.h"
#include "handler.h"
#include <stdio.h>

// A, B, Button
const uint8_t re_pins[]    = {PD2, PD3, PD5};
const uint8_t re_pins_size = sizeof(re_pins) / sizeof(re_pins[0]);

void data_handler(void) {
    // update button
    uint8_t data = 0x00;
    for (int i = re_pins_size - 1; i >= 0; i--) {
        data <<= 1;
        if (funDigitalRead(re_pins[i]) == 1) {
            data |= 0x01;
        }
    }
    update_i2c_register(Module_v2_Register_GET_DATA, data);
}

int main() {
    start_handling(NULL, 0, NULL, 0, re_pins, re_pins_size, Module_v2_Type_RE);
}
