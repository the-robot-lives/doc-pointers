CARGO ?= cargo
MIX ?= mix
INSTALL_DIR ?= $(HOME)/.local/bin
DIST_DIR ?= dist

UNAME_S := $(shell uname -s | tr '[:upper:]' '[:lower:]')
UNAME_M := $(shell uname -m)
OS ?= $(UNAME_S)
ifeq ($(UNAME_M),x86_64)
  ARCH ?= amd64
else ifeq ($(UNAME_M),aarch64)
  ARCH ?= arm64
else ifeq ($(UNAME_M),arm64)
  ARCH ?= arm64
else
  ARCH ?= $(UNAME_M)
endif

PACKAGE_NAME ?= doc-pointers-$(OS)-$(ARCH)
PACKAGE_STAGE := $(DIST_DIR)/$(PACKAGE_NAME)
PACKAGE_ARCHIVE := $(DIST_DIR)/$(PACKAGE_NAME).tar.gz

.PHONY: cli-build cli-test cli-install release-build standalone-package clean-dist

cli-build:
	$(CARGO) build --release --manifest-path rust/Cargo.toml --bin doc-pointers

cli-test:
	$(CARGO) test --manifest-path rust/Cargo.toml

cli-install: cli-build
	install -d "$(INSTALL_DIR)"
	install -m 755 rust/target/release/doc-pointers "$(INSTALL_DIR)/doc-pointers"

release-build:
	@if [ ! -d deps ]; then MIX_ENV=prod $(MIX) deps.get --only prod; fi
	MIX_ENV=prod $(MIX) release --overwrite

standalone-package: cli-build release-build
	rm -rf "$(PACKAGE_STAGE)" "$(PACKAGE_ARCHIVE)"
	install -d "$(PACKAGE_STAGE)/bin" "$(PACKAGE_STAGE)/release"
	install -m 755 rust/target/release/doc-pointers "$(PACKAGE_STAGE)/bin/doc-pointers"
	install -m 755 bin/doc-pointers-mcp "$(PACKAGE_STAGE)/bin/doc-pointers-mcp"
	cp -Rp _build/prod/rel/doc_pointers/. "$(PACKAGE_STAGE)/release/"
	install -m 644 README.md "$(PACKAGE_STAGE)/README.md"
	@if [ -f INSTALL.md ]; then install -m 644 INSTALL.md "$(PACKAGE_STAGE)/INSTALL.md"; fi
	tar -C "$(DIST_DIR)" -czf "$(PACKAGE_ARCHIVE)" "$(PACKAGE_NAME)"
	@echo "Built standalone package: $(PACKAGE_ARCHIVE)"

clean-dist:
	rm -rf "$(DIST_DIR)"
