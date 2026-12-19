CROSS_COMPILE ?= /opt/riscv64--glibc--bleeding-edge-2020.08-1/bin/riscv64-linux-

CC = $(CROSS_COMPILE)gcc

ROOT_DIR = ../..
DRM_DIR = $(ROOT_DIR)/output/libdrm/staging/usr
OUTPUT_DIR = $(ROOT_DIR)/output/bootlogo

TARGET = $(OUTPUT_DIR)/bootlogo

CFLAGS = -Wall -Wextra -O2
CFLAGS += -I$(DRM_DIR)/include
CFLAGS += -I$(DRM_DIR)/include/libdrm

LDFLAGS = -L$(DRM_DIR)/lib
LDLIBS = -ldrm

.PHONY: all clean

all: $(TARGET)

$(TARGET): main.c Makefile $(DRM_DIR)/lib/libdrm.so
	mkdir -p $(OUTPUT_DIR)
	$(CC) $(CFLAGS) main.c -o $@ $(LDFLAGS) $(LDLIBS)

clean:
	rm -f $(TARGET)