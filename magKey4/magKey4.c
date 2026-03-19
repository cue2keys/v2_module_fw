#include "ch32fun.h"
#include "handler.h"
#include <stdio.h>
#include "debug_print.h"

const uint8_t analog_channels[]    = {3, 4, 5, 6};
const uint8_t analog_channels_size = sizeof(analog_channels) / sizeof(analog_channels[0]);

/*
 * initialize adc for polling
 */
void adc_init(void) {
    // ADCCLK = 1 MHz => RCC_ADCPRE divide by 48
    // ADC_CLK_MODE = 0 -- HB clock divides to make ADC clock
    // ADC_CLK_ADJ = 0 -- 1/2 duty cycle high level ADC clock
    RCC->CFGR0 = (RCC->CFGR0 & ~(RCC_ADCPRE | RCC_CFGR0_ADC_CLK_MODE | RCC_CFGR0_ADC_CLK_ADJ)) | RCC_ADCPRE_DIV48;

    // Enable GPIOD and ADC
    RCC->PB2PCENR |= RCC_ADCEN | RCC_IOPDEN;

    // set pin to analog input
    for (size_t i = 0; i < analog_channels_size; i++) {
        uint8_t ch = analog_channels[i];
        GPIOD->CFGLR &= ~(GPIO_CFGLR_MASK << (4 * ch));
        GPIOD->CFGLR |= (GPIO_CFGLR_IN_ANALOG << (4 * ch));
    }

    // Reset the ADC to init all regs
    RCC->PB2PRSTR |= RCC_ADC1RST;
    RCC->PB2PRSTR &= ~RCC_ADC1RST;

    // Turn on ADC module
    ADC1->CTLR2 |= ADC_ADON;

    const int sample_time = 4; // 1.5, 7.5, 13.5, 28.5, 41.5, 55.5, 71.5, 239.5

    for (size_t i = 0; i < analog_channels_size; i++) {
        uint8_t ch = analog_channels[i];
        // cycles set sampling time for chl 3
        ADC1->SAMPTR2 &= ~(ADC_SMP0 << (3 * ch));
        ADC1->SAMPTR2 |= sample_time << (3 * ch);
    }

    // set External trigger event to SWSTART
    ADC1->CTLR2 = ADC1->CTLR2 & ~ADC_EXTSEL_SWSTART;
}

/*
 * start conversion, wait and return result
 */
uint16_t adc_get(uint8_t analogCh) {
    ADC1->RSQR1 = 0;
    ADC1->RSQR2 = 0;
    ADC1->RSQR3 = analogCh;

    // start sw conversion (auto clears)
    ADC1->CTLR2 |= ADC_FLAG_STRT;

    // wait for conversion complete
    while (!(ADC1->STATR & ADC_EOC))
        ;

    // get result
    return ADC1->RDATAR;
}

void init_custom(void) {
    adc_init();
}

void pack_adc_values_and_set_register(uint16_t *adc_values, size_t num_values, uint8_t bits_per_value, size_t total_bytes, Module_v2_Register_enum_t start_reg) {
    if (!adc_values || num_values == 0 || bits_per_value == 0 || total_bytes == 0) return;

    uint8_t send_data[total_bytes];
    for (size_t i = 0; i < total_bytes; i++) {
        send_data[i] = 0;
    }

    // Use the most significant bits of the 12-bit ADC value when downsampling.
    uint8_t bit_shift  = (bits_per_value >= 12) ? 0 : (uint8_t)(12 - bits_per_value);
    size_t  total_bits = num_values * (size_t)bits_per_value;

    // send_data
    for (size_t byte_index = 0; byte_index < total_bytes; byte_index++) {
        for (uint8_t bit_in_byte = 0; bit_in_byte < 8; bit_in_byte++) {
            size_t linear_bit = byte_index * 8 + bit_in_byte;
            if (linear_bit >= total_bits) {
                continue;
            }

            size_t adc_index = linear_bit / bits_per_value;
            size_t bit_index = linear_bit % bits_per_value;
            if (adc_values[adc_index] & (1u << (bit_index + bit_shift))) {
                send_data[byte_index] |= (uint8_t)(1u << bit_in_byte);
            }
        }
    }

    for (size_t i = 0; i < total_bytes; i++) {
        update_i2c_register(start_reg + i, send_data[i]);
    }
}

void data_handler(void) {
    uint16_t adc_values[analog_channels_size];
    for (int i = 0; i < analog_channels_size; i++) {
        adc_values[i] = adc_get(analog_channels[i]);
        // just for debug
        if (adc_values[i] > 3800) {
            debug_printf("KEY%d Pressed!\r\n", i + 1);
        }
    }

    // 12*4 = 48 bits (6 bytes)
    pack_adc_values_and_set_register(adc_values, analog_channels_size, 12, 6, Module_v2_MagKeyRegister_GET_DATA_6_BYTES);
    // 8*4 = 32 bits (4 bytes)
    pack_adc_values_and_set_register(adc_values, analog_channels_size, 8, 4, Module_v2_MagKeyRegister_GET_DATA_4_BYTES);
    // 4*4 = 16 bits (2 bytes)
    pack_adc_values_and_set_register(adc_values, analog_channels_size, 4, 2, Module_v2_MagKeyRegister_GET_DATA_2_BYTES);
    // 2*4 = 8 bits (1 byte)
    pack_adc_values_and_set_register(adc_values, analog_channels_size, 2, 1, Module_v2_MagKeyRegister_GET_DATA_1_BYTE);
}

int main() {
    start_handling(NULL, 0, NULL, 0, NULL, 0, Module_v2_Type_MAGKEY4);
}
