#pragma once

#include "ch32fun.h"
#include <stdio.h>

const uint32_t UID_BASE = 0x1FFFF7E8;

uint32_t get_uid_part(uint8_t index) {
    if (index > 1) {
        return 0;
    }
    uint32_t *uid_ptr = (uint32_t *)UID_BASE;
    return (*(uid_ptr + index));
}
