BLOOD ?= blood
PYTHON ?= python3
RUNS ?= 15
BATCH_RUNS ?= 7
REPEAT ?= 10

.PHONY: all deps build wasm check lint test verify runtimes bootstrap benchmark report compare

all: build

deps:
	$(BLOOD) pkg fetch --frozen

build: deps
	mkdir -p bin
	$(BLOOD) build --release -o bin/blood-ruby

wasm: deps
	mkdir -p bin
	$(BLOOD) build --release --target wasm32-wasip1 -o bin/blood-ruby.wasm

check: deps
	$(BLOOD) check

lint: deps
	$(BLOOD) lint src/*.blood tests/*.blood

test: deps
	$(BLOOD) test

runtimes:
	./tools/build-runtimes.sh

verify: build
	$(PYTHON) tools/benchmark.py --verify-only

bootstrap: build
	$(PYTHON) tools/bootstrap.py --output results/bootstrap.json

benchmark: build
	$(PYTHON) tools/benchmark.py --runs $(RUNS) --output results/single.json
	$(PYTHON) tools/benchmark.py --repeat $(REPEAT) --runs $(BATCH_RUNS) --warmup 1 --rss-runs 0 --output results/batch.json

report:
	$(PYTHON) tools/report.py

# Keep other test processes off the benchmark core while measuring.
.NOTPARALLEL: compare
compare: verify bootstrap benchmark report
