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
I2C_SEQ_WRITER?=../tools/write-i2c-seq.sh
I2C_WRITTEN_ADDRS?=../tmp/i2c_written_addrs.txt
I2C_WRITE_INTERVAL?=5

flash : cv_flash
clean : cv_clean

# Flash a pre-built binary without building.
#   make flash_bin BIN=path/to/firmware.bin
#   make flash_bin BIN=path/to/firmware.bin SECTION=flash
flash_bin : $(MINICHLINK)/minichlink
	@if [ -z "$(BIN)" ]; then echo "Error: BIN not set. Usage: make flash_bin BIN=path/to/file.bin"; exit 1; fi
	@if [ ! -f "$(BIN)" ]; then echo "Error: $(BIN) not found"; exit 1; fi
	$(MINICHLINK)/minichlink -w $(BIN) $(or $(SECTION),$(WRITE_SECTION)) -b

# Flash the firmware and write the I2C address to option bytes in one pass.
# The firmware and the option byte are programmed in a single minichlink
# connection (firmware first), so a single device hookup covers both.
#   make write_i2c I2C_ADDR=20
#   make write_i2c I2C_ADDR=random
#   make write_i2c I2C_ADDR=next   # increment from the last successful write
# "next" records each successful write in $(I2C_WRITTEN_ADDRS) (gitignored)
# and skips addresses listed in $(I2C_RESERVED_ADDRS).
write_i2c : $(TARGET).bin $(MINICHLINK)/minichlink
	@if [ "$(I2C_ADDR)" = "next" ]; then \
	  exec bash "$(I2C_SEQ_WRITER)" --minichlink "$(MINICHLINK)/minichlink" \
	    --firmware "$(TARGET).bin" --write-section "$(WRITE_SECTION)" \
	    --reserved-file "$(I2C_RESERVED_ADDRS)" --mode next --state-file "$(I2C_WRITTEN_ADDRS)" --once; \
	elif [ "$(I2C_ADDR)" = "random" ]; then \
	  exec bash "$(I2C_SEQ_WRITER)" --minichlink "$(MINICHLINK)/minichlink" \
	    --firmware "$(TARGET).bin" --write-section "$(WRITE_SECTION)" \
	    --reserved-file "$(I2C_RESERVED_ADDRS)" --mode random --once; \
	elif [ -n "$(I2C_ADDR)" ]; then \
	  exec bash "$(I2C_SEQ_WRITER)" --minichlink "$(MINICHLINK)/minichlink" \
	    --firmware "$(TARGET).bin" --write-section "$(WRITE_SECTION)" \
	    --addr "$(I2C_ADDR)" --once; \
	else \
	  echo "Error: I2C_ADDR not set"; exit 1; \
	fi

# Repeatedly flash the firmware and write the next I2C address (Ctrl-C to stop).
# Each attempt programs firmware + the next available address in one connection;
# a failed attempt (e.g. no module attached) changes nothing, and only a
# successful write advances. Swap to the next module after each success.
#   make write_i2c_loop
#   make write_i2c_loop I2C_WRITE_INTERVAL=10
write_i2c_loop : $(TARGET).bin $(MINICHLINK)/minichlink
	@bash "$(I2C_SEQ_WRITER)" --minichlink "$(MINICHLINK)/minichlink" \
	  --firmware "$(TARGET).bin" --write-section "$(WRITE_SECTION)" \
	  --reserved-file "$(I2C_RESERVED_ADDRS)" --mode next --state-file "$(I2C_WRITTEN_ADDRS)" \
	  --interval "$(I2C_WRITE_INTERVAL)"
