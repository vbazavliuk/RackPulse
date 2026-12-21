.PHONY: help test test-core test-agent agent-build agent-docker xcodegen clean

help:
	@echo "RackPulse build & test targets:"
	@echo "  make test         - Run Swift core tests and Go agent tests (if go is installed)"
	@echo "  make test-core    - Run RackPulseCore Swift Package unit tests"
	@echo "  make test-agent   - Run rackpulse-agent Go unit tests"
	@echo "  make agent-build  - Build rackpulse-agent binary into agent/bin/"
	@echo "  make agent-docker - Build rackpulse-agent Docker image"
	@echo "  make xcodegen     - Generate RackPulse.xcodeproj from project.yml"
	@echo "  make clean        - Remove build artifacts"

test: test-core
	@if command -v go >/dev/null 2>&1; then $(MAKE) test-agent; else echo "Skipping Go tests (go not installed)"; fi

test-core:
	cd Packages/RackPulseCore && swift test

test-agent:
	cd agent && go test -v ./...

agent-build:
	mkdir -p agent/bin
	cd agent && CGO_ENABLED=0 go build -trimpath -ldflags="-s -w" -o bin/rackpulse-agent ./cmd/rackpulse-agent

agent-docker:
	docker build -t rackpulse-agent:latest ./agent

xcodegen:
	xcodegen generate

clean:
	rm -rf Packages/RackPulseCore/.build agent/bin build DerivedData
