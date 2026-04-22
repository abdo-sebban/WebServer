AS := as
LD := ld

SRC := src/main.s
OBJ_DIR := obj
BIN_DIR := bin
OBJ := $(OBJ_DIR)/main.o
BIN := $(BIN_DIR)/main

.DEFAULT_GOAL := build

.PHONY: build run clean rebuild dirs

build: $(BIN)

dirs:
	mkdir -p $(OBJ_DIR) $(BIN_DIR)

$(OBJ): $(SRC) | dirs
	$(AS) $(SRC) -o $(OBJ)

$(BIN): $(OBJ) | dirs
	$(LD) $(OBJ) -o $(BIN)

run: build
	$(BIN)

clean:
	rm -rf $(OBJ_DIR) $(BIN_DIR)

rebuild: clean build
