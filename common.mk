all : flash

# EXTRA_CFLAGS+=-DDEBUG

TARGET_MCU?=CH32V006
EXTRA_CFLAGS+=-I../v2_common
ADDITIONAL_C_FILES+=../v2_common/handler.c
EXTRA_CFLAGS+=-I../generated/include
EXTRA_CFLAGS+=-I../vendor/flatcc/include

ifneq ($(shell command -v riscv64-unknown-elf-gcc >/dev/null 2>&1 && echo yes),)
NEWLIB?=$(shell riscv64-unknown-elf-gcc -print-sysroot)/include
else ifneq ($(shell command -v riscv-none-elf-gcc >/dev/null 2>&1 && echo yes),)
NEWLIB?=$(shell riscv-none-elf-gcc -print-sysroot)/include
else ifneq ($(shell command -v riscv64-elf-gcc >/dev/null 2>&1 && echo yes),)
NEWLIB?=$(shell riscv64-elf-gcc -print-sysroot)/include
endif

include ../vendor/ch32fun/ch32fun/ch32fun.mk

I2C_RESERVED_ADDRS?=../i2c_reserved_addrs.txt
I2C_ADDR_HELPER?=../tools/select-i2c-address.sh

flash : cv_flash
clean : cv_clean

# Flash a pre-built binary without building.
#   make flash_bin BIN=path/to/firmware.bin
#   make flash_bin BIN=path/to/firmware.bin SECTION=flash
flash_bin : $(MINICHLINK)/minichlink
	@if [ -z "$(BIN)" ]; then echo "Error: BIN not set. Usage: make flash_bin BIN=path/to/file.bin"; exit 1; fi
	@if [ ! -f "$(BIN)" ]; then echo "Error: $(BIN) not found"; exit 1; fi
	$(MINICHLINK)/minichlink -w $(BIN) $(or $(SECTION),$(WRITE_SECTION)) -b

# Write I2C address to option bytes.
#   make write_i2c I2C_ADDR=20
#   make write_i2c I2C_ADDR=random
write_i2c :
	@if [ "$(I2C_ADDR)" = "random" ]; then \
	  ADDR=$$(bash "$(I2C_ADDR_HELPER)" --reserved-file "$(I2C_RESERVED_ADDRS)" --mode random); \
	  if [ -z "$$ADDR" ]; then echo "Error: no available I2C address"; exit 1; fi; \
	elif [ -n "$(I2C_ADDR)" ]; then \
	  ADDR=$(I2C_ADDR); \
	else \
	  echo "Error: I2C_ADDR not set"; exit 1; \
	fi; \
	echo "Writing I2C address 0x$$ADDR to option bytes..."; \
	ADDR_DEC=$$((0x$$ADDR)); \
	ADDR_COMP=$$((255 - ADDR_DEC)); \
	printf "\\x$$(printf '%02x' $$ADDR_DEC)\\x$$(printf '%02x' $$ADDR_COMP)" > /tmp/i2c_ob.bin && \
	$(MINICHLINK)/minichlink -w /tmp/i2c_ob.bin option+4 -b && \
	rm -f /tmp/i2c_ob.bin
