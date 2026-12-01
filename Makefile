NAME   := lz
HOST   := $(shell rustc -vV | awk '/^host:/ {print $$2}')
TARGET ?= $(subst -unknown-linux-gnu,-unknown-linux-musl,$(HOST))
TARGET_ENV := $(shell printf '%s' "$(TARGET)" | tr '[:lower:]-' '[:upper:]_')
CARGO_CMD  := $(if $(findstring -linux-musl,$(TARGET)),$(shell command -v musl-cargo 2>/dev/null || printf cargo),cargo)
KACHE_BIN_DIR ?= $(patsubst %/,%,$(dir $(shell command -v kache)))
KACHE_CACHE_DIR ?=
KACHE_DOCKER_ARGS := $(if $(KACHE_BIN_DIR),-v "$(KACHE_BIN_DIR)/kache:/usr/local/bin/kache:ro" -v "$(KACHE_BIN_DIR)/kache-engine:/usr/local/bin/kache-engine:ro" -e RUSTC_WRAPPER=kache -e KACHE_BUILD_SCRIPT_CACHE=0) $(if $(KACHE_CACHE_DIR),-v "$(KACHE_CACHE_DIR):/kache" -e KACHE_CACHE_DIR=/kache --tmpfs /kache-runtime -e KACHE_RUNTIME_DIR=/kache-runtime)
cargo = $(if $(findstring -linux-musl,$(TARGET)),,$(if $(filter test,$(1)),CARGO_TARGET_$(TARGET_ENV)_LINKER=clang ,)) MUSL_TARGET="$(TARGET)" MUSL_BUILD_MODE="$(1)" $(CARGO_CMD)

RUSTYBENCH_DEFAULT := $(CURDIR)/.work/tools/bin/rustybench
RUSTYBENCH ?= "$(RUSTYBENCH_DEFAULT)"

.PHONY: setup build release install test test-ci coverage pc bump-version lint verify-release bench bench-check bench-list bench-syscalls rustybench

setup:
	rustup show active-toolchain
	prek install --install-hooks

build:
	$(call cargo,dev) build

release:
	$(call cargo,release-static) clean -p $(NAME) --profile dist --target $(TARGET)
	RUSTFLAGS="-Zlocation-detail=none -Zunstable-options -Cpanic=immediate-abort" \
	$(call cargo,release-static) build --profile dist -p $(NAME) \
	  -Z build-std=std \
	  -Z build-std-features= \
	  --target $(TARGET)

test:
	$(call cargo,test) test --quiet

coverage:
	cargo llvm-cov --branch --lib --test cli_help --summary-only

test-ci:
ifeq ($(CI_TEST_MODE),macos)
	cargo test --workspace --lib --tests --no-fail-fast
else ifeq ($(CI_TEST_MODE),musl)
	docker run --rm --init --platform "$(CI_TEST_PLATFORM)" $(KACHE_DOCKER_ARGS) -e CI -v "$(CURDIR):/lz" -w /lz \
		lz-builder:$(TARGET) sh -ec 'cargo clippy --workspace --all-targets -- -D warnings; make test TARGET=$(TARGET)'
else
	@test -x "target/$(TARGET)/dist/$(NAME)" || { echo 'run make release first' >&2; exit 1; }
	$(call cargo,test) test --quiet --release
endif

verify-release:
	@test -f "target/$(TARGET)/dist/$(NAME)"
	@if echo "$(TARGET)" | grep -q -- '-linux-musl$$'; then \
		command -v readelf >/dev/null || { echo 'readelf is required for release verification'; exit 1; }; \
		file "target/$(TARGET)/dist/$(NAME)" | grep -Eq 'static-pie linked|statically linked' || { echo 'release is not statically linked'; exit 1; }; \
		file "target/$(TARGET)/dist/$(NAME)" | grep -q 'stripped' || { echo 'release is not stripped'; exit 1; }; \
		! readelf -l "target/$(TARGET)/dist/$(NAME)" | grep -q INTERP || { echo 'release has a dynamic ELF interpreter'; exit 1; }; \
		! readelf -d "target/$(TARGET)/dist/$(NAME)" | grep -q NEEDED || { echo 'release has dynamic dependencies'; exit 1; }; \
	else \
		echo "Skipping ELF checks for $(TARGET)"; \
	fi

install: release
	@set -eu; \
	  install_dir="$(HOME)/usr/bin"; \
	  mkdir -p "$$install_dir"; \
	  install -m 755 "target/$(TARGET)/dist/$(NAME)" "$$install_dir/$(NAME)"; \
	  if test "$$(uname -s)" = Darwin; then codesign -fs - "$$install_dir/$(NAME)"; fi

pc:
	prek run --quiet --all-files

lint:
	cargo clippy --workspace --all-targets -- -D warnings

ifeq ($(RUSTYBENCH),"$(RUSTYBENCH_DEFAULT)")
bench-syscalls: rustybench
endif

rustybench:
	@mkdir -p "$(CURDIR)/.work/tmp" "$(CURDIR)/.work/tools"
	@if test ! -x "$(RUSTYBENCH_DEFAULT)"; then TMPDIR="$(CURDIR)/.work/tmp" cargo install rustybench --version 0.3.0 --locked --root "$(CURDIR)/.work/tools"; fi

BENCH_ARGS = --tier $(if $(TIER),$(TIER),change) $(foreach w,$(WORKLOAD),--workload $(w)) $(foreach a,$(AREA),--area $(a)) $(foreach s,$(SKIP),--skip $(s)) $(if $(DRY_RUN),--dry-run,)

bench:
	@TMPDIR="$(CURDIR)/.work/tmp" python3 benches/driver.py $(BENCH_ARGS)

bench-check:
	@TMPDIR="$(CURDIR)/.work/tmp" python3 benches/driver.py $(BENCH_ARGS) --check

bench-list:
	@python3 benches/driver.py --list

bench-syscalls:
	@TMPDIR="$(CURDIR)/.work/tmp" $(RUSTYBENCH) syscalls --root "$(CURDIR)"

# Usage: make bump-version [V=x.y.z]
# Without V, increments the patch version.
bump-version:
ifndef V
	$(eval OLD := $(shell sed -n 's/^version = "\(.*\)"/\1/p' Cargo.toml))
	$(eval V := $(shell echo "$(OLD)" | awk -F. '{printf "%d.%d.%d", $$1, $$2, $$3+1}'))
endif
	@set -eu; tmp=$$(mktemp ./Cargo.toml.XXXXXX); trap 'rm -f "$$tmp"' 0; trap 'rm -f "$$tmp"; trap - HUP; kill -HUP "$$$$"' HUP; trap 'rm -f "$$tmp"; trap - INT; kill -INT "$$$$"' INT; trap 'rm -f "$$tmp"; trap - TERM; kill -TERM "$$$$"' TERM; sed 's/^version = ".*"/version = "$(V)"/' Cargo.toml > "$$tmp"; mv "$$tmp" Cargo.toml
	cargo check --quiet 2>/dev/null
	git add Cargo.toml Cargo.lock
	git commit -m "bump version to $(V)"

.PHONY: parity-setup parity-test
parity-setup:
	@mkdir -p "$(CURDIR)/.work/tmp"
	TMPDIR="$(CURDIR)/.work/tmp" python3 tests/parity/setup.py
	TMPDIR="$(CURDIR)/.work/tmp" cargo fetch --locked

parity-test:
	@TMPDIR="$(CURDIR)/.work/tmp" python3 tests/parity/setup.py --verify >/dev/null
	TMPDIR="$(CURDIR)/.work/tmp" CARGO_NET_OFFLINE=true cargo test --test parity -- $(if $(CASE),--case $(CASE),) $(if $(GROUP),--group $(GROUP),) $(if $(SHARD),--shard $(SHARD),) --mode $(if $(MODE),$(MODE),admitted)

.PHONY: parity-selftest
parity-selftest:
	TMPDIR="$(CURDIR)/.work/tmp" CARGO_NET_OFFLINE=true cargo test --test parity -- --selftest

.PHONY: parity-baseline parity-inventory-check parity-report parity-upstream
parity-baseline:
	@mkdir -p "$(CURDIR)/.work/tools/baseline-source" "$(CURDIR)/.work/tmp"
	@if test ! -f "$(CURDIR)/.work/tools/baseline-source/Cargo.toml"; then git archive 2ae5660205fb1b114610750ede846845196872ee | tar -x -C "$(CURDIR)/.work/tools/baseline-source"; fi
	TMPDIR="$(CURDIR)/.work/tmp" CARGO_NET_OFFLINE=true cargo build --locked --manifest-path "$(CURDIR)/.work/tools/baseline-source/Cargo.toml" --target-dir "$(CURDIR)/.work/tools/baseline-target"
	TMPDIR="$(CURDIR)/.work/tmp" CARGO_NET_OFFLINE=true cargo test --test parity -- --baseline $(if $(SHARD),--shard $(SHARD),) --mode all

parity-inventory-check:
	TMPDIR="$(CURDIR)/.work/tmp" CARGO_NET_OFFLINE=true cargo test --test parity -- --inventory-check

parity-report:
	TMPDIR="$(CURDIR)/.work/tmp" CARGO_NET_OFFLINE=true cargo test --test parity -- --report

parity-upstream:
	TMPDIR="$(CURDIR)/.work/tmp" python3 tests/parity/upstream.py

.PHONY: parity-fuzz
parity-fuzz:
	@TMPDIR="$(CURDIR)/.work/tmp" python3 tests/parity/setup.py --verify >/dev/null
	TMPDIR="$(CURDIR)/.work/tmp" CARGO_NET_OFFLINE=true cargo test --test parity -- --fuzz --seed $(if $(SEED),$(SEED),0) --cases $(if $(CASES),$(CASES),50)

.PHONY: clean
clean:
	@if test -L ./target || { test -e ./target && ! test -d ./target; }; then \
	  printf '%s\n' 'make clean: ./target must be a local build directory' >&2; exit 1; \
	fi
	rm -rf -- ./target
