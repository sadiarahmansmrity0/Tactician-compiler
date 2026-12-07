CC = gcc
FLEX = flex
BISON = bison
CFLAGS ?= -std=c99 -Wall -Wextra -pedantic -Isrc/lexer -Isrc/core -Isrc/core/ast -Isrc/core/common -Isrc/core/semantic -Isrc/core/symbol_table -Isrc/core/tac -Isrc/core/interpreter
BUILD_DIR = build
LEXER_C = $(BUILD_DIR)/lexer.c
LEXER_EXE = $(BUILD_DIR)/tactician-lexer.exe
LEXER_SOURCES = src/lexer/token.c src/lexer/lexer_driver.c
PARSER_C = $(BUILD_DIR)/parser.tab.c
PARSER_H = $(BUILD_DIR)/parser.tab.h
PARSER_EXE = $(BUILD_DIR)/tactician-parser.exe
PARSER_CORE_SOURCES = src/lexer/token.c src/core/ast/ast.c src/parser/lexer_adapter.c
PARSER_SOURCES = $(PARSER_CORE_SOURCES) src/parser/parser_driver.c
SYMBOL_TABLE_EXE = $(BUILD_DIR)/tactician-symbol-table.exe
SYMBOL_TABLE_TEST_EXE = $(BUILD_DIR)/symbol-table-tests.exe
SYMBOL_TABLE_SOURCE = src/core/symbol_table/symbol_table.c
SEMANTIC_EXE = $(BUILD_DIR)/tactician-semantic.exe
SEMANTIC_CORE = src/core/semantic/semantic.c
SEMANTIC_SOURCES = $(SEMANTIC_CORE) src/semantic/semantic_driver.c
TAC_EXE = $(BUILD_DIR)/tactician-tac.exe
TAC_TEST_EXE = $(BUILD_DIR)/tac-tests.exe
TAC_CORE = src/core/tac/tac.c
INTERP_CORE = src/core/interpreter/interpreter.c
DRIVER_EXE = $(BUILD_DIR)/tactician.exe
FRONTEND_SOURCES = src/frontend/token.c src/frontend/lexer_support.c src/frontend/lexer_adapter.c
FRONTEND_HEADERS = $(wildcard src/frontend/*.h)
LANG_CFLAGS = -std=c99 -Wall -Wextra -pedantic -O1 -Isrc/frontend -Isrc/core -Isrc/core/ast -Isrc/core/common -Isrc/core/semantic -Isrc/core/symbol_table -Isrc/core/tac -Isrc/core/interpreter

.PHONY: all lexer parser symbol-table semantic tac driver c cpp java test java-test interp-test clean

all: tac

lexer: $(LEXER_EXE)

$(BUILD_DIR):
	mkdir -p $(BUILD_DIR)

$(LEXER_C): src/lexer/lexer.l | $(BUILD_DIR)
	$(FLEX) -o $@ $<

$(LEXER_EXE): $(LEXER_C) $(LEXER_SOURCES) src/lexer/lexer.h src/lexer/token.h src/core/common/source_location.h
	$(CC) $(CFLAGS) -o $@ $(LEXER_C) $(LEXER_SOURCES)

$(PARSER_C): src/parser/parser.y src/parser/parser.h src/parser/lexer_adapter.h src/core/ast/ast.h | $(BUILD_DIR)
	$(BISON) -d -o $@ src/parser/parser.y

$(PARSER_H): $(PARSER_C)
	@test -f $@ || $(BISON) -d -o $(PARSER_C) src/parser/parser.y

$(PARSER_EXE): $(PARSER_C) $(PARSER_H) $(LEXER_C) $(PARSER_SOURCES) src/parser/parser.h src/core/ast/ast.h src/lexer/lexer.h src/lexer/token.h src/core/common/source_location.h
	$(CC) $(CFLAGS) -Ibuild -Isrc/parser -o $@ $(PARSER_C) $(LEXER_C) $(PARSER_SOURCES)

parser: $(PARSER_EXE)

$(SYMBOL_TABLE_EXE): $(PARSER_C) $(PARSER_H) $(LEXER_C) $(PARSER_CORE_SOURCES) $(SYMBOL_TABLE_SOURCE) src/symbol_table/symbol_table_driver.c src/core/symbol_table/symbol_table.h src/parser/parser.h src/core/ast/ast.h src/lexer/lexer.h src/lexer/token.h src/core/common/source_location.h
	$(CC) $(CFLAGS) -Ibuild -Isrc/parser -o $@ $(PARSER_C) $(LEXER_C) $(PARSER_CORE_SOURCES) $(SYMBOL_TABLE_SOURCE) src/symbol_table/symbol_table_driver.c

$(SYMBOL_TABLE_TEST_EXE): $(PARSER_C) $(PARSER_H) $(LEXER_C) $(PARSER_CORE_SOURCES) $(SYMBOL_TABLE_SOURCE) tests/symbol_table_unit.c src/core/symbol_table/symbol_table.h src/parser/parser.h src/core/ast/ast.h src/lexer/lexer.h src/lexer/token.h src/core/common/source_location.h
	$(CC) $(CFLAGS) -Ibuild -Isrc/parser -o $@ $(PARSER_C) $(LEXER_C) $(PARSER_CORE_SOURCES) $(SYMBOL_TABLE_SOURCE) tests/symbol_table_unit.c

symbol-table: $(SYMBOL_TABLE_EXE)

$(SEMANTIC_EXE): $(PARSER_C) $(PARSER_H) $(LEXER_C) $(PARSER_CORE_SOURCES) $(SYMBOL_TABLE_SOURCE) $(SEMANTIC_SOURCES) src/core/semantic/semantic.h src/core/symbol_table/symbol_table.h src/parser/parser.h src/core/ast/ast.h src/lexer/lexer.h src/lexer/token.h src/core/common/source_location.h
	$(CC) $(CFLAGS) -Ibuild -Isrc/parser -o $@ $(PARSER_C) $(LEXER_C) $(PARSER_CORE_SOURCES) $(SYMBOL_TABLE_SOURCE) $(SEMANTIC_SOURCES)

semantic: $(SEMANTIC_EXE)

$(TAC_EXE): $(PARSER_C) $(PARSER_H) $(LEXER_C) $(PARSER_CORE_SOURCES) $(SYMBOL_TABLE_SOURCE) $(SEMANTIC_CORE) $(TAC_CORE) src/core/tac/tac.h src/tac/tac_driver.c src/core/semantic/semantic.h src/core/symbol_table/symbol_table.h src/parser/parser.h src/core/ast/ast.h src/lexer/lexer.h src/lexer/token.h src/core/common/source_location.h
	$(CC) $(CFLAGS) -Ibuild -Isrc/parser -o $@ $(PARSER_C) $(LEXER_C) $(PARSER_CORE_SOURCES) $(SYMBOL_TABLE_SOURCE) $(SEMANTIC_CORE) $(TAC_CORE) src/tac/tac_driver.c

tac: $(TAC_EXE)

$(DRIVER_EXE): $(PARSER_C) $(PARSER_H) $(LEXER_C) $(PARSER_CORE_SOURCES) $(SYMBOL_TABLE_SOURCE) $(SEMANTIC_CORE) $(TAC_CORE) $(INTERP_CORE) src/main.c src/core/tac/tac.h src/core/semantic/semantic.h src/core/symbol_table/symbol_table.h src/core/interpreter/interpreter.h src/parser/parser.h src/core/ast/ast.h src/lexer/lexer.h src/lexer/token.h src/core/common/source_location.h
	$(CC) $(CFLAGS) -Ibuild -Isrc/parser -o $@ $(PARSER_C) $(LEXER_C) $(PARSER_CORE_SOURCES) $(SYMBOL_TABLE_SOURCE) $(SEMANTIC_CORE) $(TAC_CORE) $(INTERP_CORE) src/main.c

driver: $(DRIVER_EXE)

$(BUILD_DIR)/c/parser.tab.c $(BUILD_DIR)/c/parser.tab.h: src/lang/c/parser.y $(FRONTEND_HEADERS) src/core/ast/ast.h
	mkdir -p $(BUILD_DIR)/c
	$(BISON) -d -o $(BUILD_DIR)/c/parser.tab.c $<

$(BUILD_DIR)/c/lexer.c: src/lang/c/lexer.l $(FRONTEND_HEADERS)
	mkdir -p $(BUILD_DIR)/c
	$(FLEX) -o $@ $<

$(BUILD_DIR)/c/lexer.o: $(BUILD_DIR)/c/lexer.c $(FRONTEND_HEADERS)
	$(CC) -std=c99 -O1 -Isrc/frontend -c -o $@ $<

$(BUILD_DIR)/tactician-c.exe: $(BUILD_DIR)/c/parser.tab.c $(BUILD_DIR)/c/parser.tab.h $(BUILD_DIR)/c/lexer.o $(FRONTEND_SOURCES) src/core/ast/ast.c $(SYMBOL_TABLE_SOURCE) $(SEMANTIC_CORE) $(TAC_CORE) $(INTERP_CORE) src/main.c $(FRONTEND_HEADERS) src/core/tac/tac.h src/core/semantic/semantic.h src/core/symbol_table/symbol_table.h src/core/interpreter/interpreter.h src/core/ast/ast.h src/core/common/source_location.h
	$(CC) $(LANG_CFLAGS) -DTACTICIAN_LANG_FRONTEND -I$(BUILD_DIR)/c -o $@ $(BUILD_DIR)/c/parser.tab.c $(BUILD_DIR)/c/lexer.o $(FRONTEND_SOURCES) src/core/ast/ast.c $(SYMBOL_TABLE_SOURCE) $(SEMANTIC_CORE) $(TAC_CORE) $(INTERP_CORE) src/main.c

c: $(BUILD_DIR)/tactician-c.exe

$(BUILD_DIR)/cpp/parser.tab.c $(BUILD_DIR)/cpp/parser.tab.h: src/lang/cpp/parser.y $(FRONTEND_HEADERS) src/core/ast/ast.h
	mkdir -p $(BUILD_DIR)/cpp
	$(BISON) -d -o $(BUILD_DIR)/cpp/parser.tab.c $<

$(BUILD_DIR)/cpp/lexer.c: src/lang/cpp/lexer.l $(FRONTEND_HEADERS)
	mkdir -p $(BUILD_DIR)/cpp
	$(FLEX) -o $@ $<

$(BUILD_DIR)/cpp/lexer.o: $(BUILD_DIR)/cpp/lexer.c $(FRONTEND_HEADERS)
	$(CC) -std=c99 -O1 -Isrc/frontend -c -o $@ $<

$(BUILD_DIR)/tactician-cpp.exe: $(BUILD_DIR)/cpp/parser.tab.c $(BUILD_DIR)/cpp/parser.tab.h $(BUILD_DIR)/cpp/lexer.o $(FRONTEND_SOURCES) src/core/ast/ast.c $(SYMBOL_TABLE_SOURCE) $(SEMANTIC_CORE) $(TAC_CORE) $(INTERP_CORE) src/main.c $(FRONTEND_HEADERS) src/core/tac/tac.h src/core/semantic/semantic.h src/core/symbol_table/symbol_table.h src/core/interpreter/interpreter.h src/core/ast/ast.h src/core/common/source_location.h
	$(CC) $(LANG_CFLAGS) -DTACTICIAN_LANG_FRONTEND -I$(BUILD_DIR)/cpp -o $@ $(BUILD_DIR)/cpp/parser.tab.c $(BUILD_DIR)/cpp/lexer.o $(FRONTEND_SOURCES) src/core/ast/ast.c $(SYMBOL_TABLE_SOURCE) $(SEMANTIC_CORE) $(TAC_CORE) $(INTERP_CORE) src/main.c

cpp: $(BUILD_DIR)/tactician-cpp.exe

$(BUILD_DIR)/java/parser.tab.c $(BUILD_DIR)/java/parser.tab.h: src/lang/java/parser.y $(FRONTEND_HEADERS) src/core/ast/ast.h
	mkdir -p $(BUILD_DIR)/java
	$(BISON) -d -o $(BUILD_DIR)/java/parser.tab.c $<

$(BUILD_DIR)/java/lexer.c: src/lang/java/lexer.l $(FRONTEND_HEADERS)
	mkdir -p $(BUILD_DIR)/java
	$(FLEX) -o $@ $<

$(BUILD_DIR)/java/lexer.o: $(BUILD_DIR)/java/lexer.c $(FRONTEND_HEADERS)
	$(CC) -std=c99 -O1 -Isrc/frontend -c -o $@ $<

$(BUILD_DIR)/tactician-java.exe: $(BUILD_DIR)/java/parser.tab.c $(BUILD_DIR)/java/parser.tab.h $(BUILD_DIR)/java/lexer.o $(FRONTEND_SOURCES) src/core/ast/ast.c $(SYMBOL_TABLE_SOURCE) $(SEMANTIC_CORE) $(TAC_CORE) $(INTERP_CORE) src/main.c $(FRONTEND_HEADERS) src/core/tac/tac.h src/core/semantic/semantic.h src/core/symbol_table/symbol_table.h src/core/interpreter/interpreter.h src/core/ast/ast.h src/core/common/source_location.h
	$(CC) $(LANG_CFLAGS) -DTACTICIAN_LANG_FRONTEND -I$(BUILD_DIR)/java -o $@ $(BUILD_DIR)/java/parser.tab.c $(BUILD_DIR)/java/lexer.o $(FRONTEND_SOURCES) src/core/ast/ast.c $(SYMBOL_TABLE_SOURCE) $(SEMANTIC_CORE) $(TAC_CORE) $(INTERP_CORE) src/main.c

java: $(BUILD_DIR)/tactician-java.exe

java-test: $(BUILD_DIR)/tactician-java.exe
	sh tests/run_java_tests.sh

$(TAC_TEST_EXE): $(PARSER_C) $(PARSER_H) $(LEXER_C) $(PARSER_CORE_SOURCES) $(SYMBOL_TABLE_SOURCE) $(SEMANTIC_CORE) $(TAC_CORE) tests/tac_unit.c src/core/tac/tac.h src/core/semantic/semantic.h src/core/symbol_table/symbol_table.h src/parser/parser.h src/core/ast/ast.h src/lexer/lexer.h src/lexer/token.h src/core/common/source_location.h
	$(CC) $(CFLAGS) -Ibuild -Isrc/parser -o $@ $(PARSER_C) $(LEXER_C) $(PARSER_CORE_SOURCES) $(SYMBOL_TABLE_SOURCE) $(SEMANTIC_CORE) $(TAC_CORE) tests/tac_unit.c

test: $(LEXER_EXE) $(PARSER_EXE) $(SYMBOL_TABLE_EXE) $(SYMBOL_TABLE_TEST_EXE) $(SEMANTIC_EXE) $(TAC_EXE) $(TAC_TEST_EXE)
	sh tests/run_lexer_tests.sh
	sh tests/run_parser_tests.sh
	sh tests/run_symbol_table_tests.sh
	sh tests/run_semantic_tests.sh
	build/tac-tests.exe
	sh tests/run_tac_tests.sh

interp-test: $(DRIVER_EXE) $(BUILD_DIR)/tactician-c.exe $(BUILD_DIR)/tactician-cpp.exe $(BUILD_DIR)/tactician-java.exe
	sh tests/run_interp_tests.sh

clean:
	rm -rf $(BUILD_DIR)
