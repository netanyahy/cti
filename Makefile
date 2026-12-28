CC ?= cc
PREFIX ?= /usr/local
BINDIR ?= $(PREFIX)/bin
DATADIR ?= $(PREFIX)/share/cti
SYSCONFDIR ?= $(PREFIX)/etc
ICONDIR ?= $(PREFIX)/share/icons/hicolor/scalable/apps
APPDIR ?= $(PREFIX)/share/applications

CFLAGS ?= -O2 -Wall -Wextra
CPPFLAGS += -D_POSIX_C_SOURCE=200809L -D_XOPEN_SOURCE=700 -D__BSD_VISIBLE=1 -DSYSCONFDIR='"$(SYSCONFDIR)"' -DDATADIR='"$(DATADIR)"'
LDFLAGS ?=

TARGET = cti
SRCS = src/main.c src/terminal.c src/config.c src/buffer.c src/syntax.c \
       src/tree.c src/ui.c src/commands.c src/plugins.c src/tools.c \
       src/autocomplete.c src/json.c src/lsp.c src/discord_rpc.c
OBJS = $(SRCS:.c=.o)

.PHONY: all clean install install-desktop uninstall

all: $(TARGET)

$(TARGET): $(OBJS)
	$(CC) $(CFLAGS) $(OBJS) -o $@ $(LDFLAGS)

.SUFFIXES: .c .o

$(OBJS): src/state.h

.c.o:
	$(CC) -std=c11 $(CFLAGS) $(CPPFLAGS) -c $< -o $@

clean:
	rm -f $(OBJS) $(TARGET)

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
