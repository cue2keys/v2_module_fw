#include "ch32fun.h"
#include "debug_print.h"
#include "handler.h"
#include <stdio.h>

const uint8_t key_pins[]    = {PD2, PD3, PD5, PD6};
const uint8_t key_pins_size = sizeof(key_pins) / sizeof(key_pins[0]);

void data_handler(void) {
    // update button
    uint8_t btn = 0x00;
    for (int i = key_pins_size - 1; i >= 0; i--) {
        btn <<= 1;
        if (funDigitalRead(key_pins[i]) == 1) {
            debug_printf("KEY%d Pressed!\r\n", i + 1);
            btn |= 0x01;
        }
    }
    update_i2c_register(Module_v2_Register_GET_DATA, btn);
}

int main() {
    start_handling(NULL, 0, key_pins, key_pins_size, NULL, 0, Module_v2_Type_KEY4);
}
