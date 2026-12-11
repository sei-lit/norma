# Build norma and put it on your PATH.
#
#   make install                  # installs to ~/.local/bin/norma
#   make install PREFIX=/usr/local
#   make uninstall

PREFIX ?= $(HOME)/.local
BINDIR := $(PREFIX)/bin

.PHONY: build install uninstall

build:
	swift build -c release --product norma

install: build
	mkdir -p "$(BINDIR)"
	install -m 755 "$$(swift build -c release --show-bin-path)/norma" "$(BINDIR)/norma"
	@echo "Installed $(BINDIR)/norma"
	@command -v norma >/dev/null 2>&1 || echo "Add $(BINDIR) to your PATH to run norma by name."

uninstall:
	rm -f "$(BINDIR)/norma"
