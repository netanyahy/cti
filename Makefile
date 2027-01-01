ifeq ($(origin CXX), default)
CXX = clang++
endif
PREFIX ?= /usr/local
BINDIR ?= $(PREFIX)/bin
DATADIR ?= $(PREFIX)/share/cti
SYSCONFDIR ?= $(PREFIX)/etc
ICONDIR ?= $(PREFIX)/share/icons/hicolor/scalable/apps
APPDIR ?= $(PREFIX)/share/applications

CXXFLAGS ?= -O3 -flto=thin -fno-exceptions -fno-rtti -fomit-frame-pointer -Wall -Wextra
CPPFLAGS += -D_POSIX_C_SOURCE=200809L -D_XOPEN_SOURCE=700 -D__BSD_VISIBLE=1 -DSYSCONFDIR='"$(SYSCONFDIR)"' -DDATADIR='"$(DATADIR)"'
LDFLAGS ?= -flto=thin -fuse-ld=lld

UNAME_M := $(shell uname -m)

TARGET = cti
SRCS = src/main.cpp src/terminal.cpp src/config.cpp src/buffer.cpp src/syntax.cpp \
       src/tree.cpp src/ui.cpp src/commands.cpp src/plugins.cpp src/tools.cpp \
       src/autocomplete.cpp src/json.cpp src/lsp.cpp src/discord_rpc.cpp
ASM_SRCS =
ifeq ($(UNAME_M),x86_64)
ASM_SRCS += src/utf8_x86_64.S src/syntax_x86_64.S src/term_x86_64.S src/str_x86_64.S src/buffer_x86_64.S src/ui_x86_64.S src/json_x86_64.S src/search_x86_64.S src/codec_x86_64.S src/edit_x86_64.S src/diff_x86_64.S src/key_x86_64.S src/simd_x86_64.S
endif
ifeq ($(UNAME_M),amd64)
ASM_SRCS += src/utf8_x86_64.S src/syntax_x86_64.S src/term_x86_64.S src/str_x86_64.S src/buffer_x86_64.S src/ui_x86_64.S src/json_x86_64.S src/search_x86_64.S src/codec_x86_64.S src/edit_x86_64.S src/diff_x86_64.S src/key_x86_64.S src/simd_x86_64.S
endif

OBJS = $(SRCS:.cpp=.o) $(ASM_SRCS:.S=.o)

.PHONY: all native clean install install-desktop uninstall stats check-conf bench syntax-check tools sym-report

all: $(TARGET)

native:
	$(MAKE) clean
	$(MAKE) CXXFLAGS="-O3 -march=native -mtune=native -flto=thin -fno-exceptions -fno-rtti -fomit-frame-pointer -Wall -Wextra" LDFLAGS="-flto=thin -fuse-ld=lld" $(TARGET)

$(TARGET): $(OBJS)
	$(CXX) $(CXXFLAGS) $(OBJS) -o $@ $(LDFLAGS)

$(SRCS:.cpp=.o): src/state.h
src/ui.o src/syntax.o src/lsp.o: src/file_types.h

%.o: %.cpp
	$(CXX) -std=c++17 $(CXXFLAGS) $(CPPFLAGS) -c $< -o $@

%.o: %.S
	$(CXX) -O3 -c $< -o $@

clean:
	rm -f $(OBJS) src/*.o $(TARGET)

install-desktop:
	install -d "$(DESTDIR)$(ICONDIR)" "$(DESTDIR)$(APPDIR)"
	install -m 644 assets/cti.svg "$(DESTDIR)$(ICONDIR)/cti.svg"
	install -m 644 assets/cti.desktop "$(DESTDIR)$(APPDIR)/cti.desktop"

install: $(TARGET) install-desktop
	install -d "$(DESTDIR)$(BINDIR)"
	install -m 755 $(TARGET) "$(DESTDIR)$(BINDIR)/$(TARGET)"
	install -d "$(DESTDIR)$(DATADIR)"
	install -m 644 cti.conf "$(DESTDIR)$(DATADIR)/cti.conf"
	install -d "$(DESTDIR)$(SYSCONFDIR)"
	install -m 644 cti.conf "$(DESTDIR)$(SYSCONFDIR)/cti.conf"
	@if [ -z "$(DESTDIR)" ]; then \
		REAL_HOME="$$HOME"; \
		if [ -n "$$SUDO_USER" ]; then \
			REAL_HOME=$$(getent passwd "$$SUDO_USER" | cut -d: -f6); \
		fi; \
		if [ -n "$$REAL_HOME" ]; then \
			mkdir -p "$$REAL_HOME/.config/cti/plugins"; \
			if [ ! -f "$$REAL_HOME/.config/cti/cti.conf" ]; then \
				cp cti.conf "$$REAL_HOME/.config/cti/cti.conf"; \
				echo "Created user config at $$REAL_HOME/.config/cti/cti.conf"; \
			fi; \
			if [ -n "$$SUDO_USER" ]; then \
				chown -R "$$SUDO_USER:$$SUDO_USER" "$$REAL_HOME/.config/cti"; \
			fi; \
		fi; \
	fi
	@echo "Installed cti to $(DESTDIR)$(BINDIR)/$(TARGET)"

uninstall:
	rm -f "$(DESTDIR)$(ICONDIR)/cti.svg" "$(DESTDIR)$(APPDIR)/cti.desktop"
	rm -f "$(DESTDIR)$(BINDIR)/$(TARGET)"
	rm -f "$(DESTDIR)$(SYSCONFDIR)/cti.conf"
	rm -rf "$(DESTDIR)$(DATADIR)"
	@echo "Uninstalled cti from $(DESTDIR)$(PREFIX)"

stats:
	ruby scripts/cti_stats.rb

check-conf:
	ruby scripts/cti_conf.rb -f cti.conf

bench: $(TARGET)
	ruby scripts/cti_bench.rb

syntax-check:
	perl scripts/cti_syntax_gen.pl --audit

tools:
	cd tools/cti-index && go build -o ../../cti-index .

sym-report: $(TARGET)
	nm -S --size-sort $(TARGET) | awk -f scripts/cti_nm_report.awk
