IMAGE_NAME   ?= ollitex/pi-agent-ubuntu26
IMAGE_TAG    ?= latest
IMAGE        := $(IMAGE_NAME):$(IMAGE_TAG)
XBUILD_PLATFORM ?= linux/arm64
XBUILD_ARCH     := $(notdir $(XBUILD_PLATFORM))
XPUSH_PLATFORMS ?= linux/amd64,linux/arm64
XPUSH_BUILDER   ?= pi-multi

# Directory containing this Makefile (evaluated before any include)
MAKEFILE_DIR := $(dir $(abspath $(lastword $(MAKEFILE_LIST))))

HOST_UID     ?= 1000
HOST_GID     ?= 1000

ifeq ($(OS),Windows_NT)
	HOST_ARCH := $(PROCESSOR_ARCHITECTURE)
else
	HOST_ARCH := $(shell uname -m)
endif
ifneq ($(filter x86_64 amd64 AMD64,$(HOST_ARCH)),)
	HOST_ARCH := amd64
else ifneq ($(filter aarch64 arm64 ARM64,$(HOST_ARCH)),)
	HOST_ARCH := arm64
endif
NATIVE_PLATFORM ?= linux/$(HOST_ARCH)
NVM_PLATFORM  ?= $(NATIVE_PLATFORM)
MODELS_JSON   ?= $(CURDIR)/models.json
SETTINGS_JSON ?= $(CURDIR)/settings.json

# Everything lives in sub-folders of BASE_DIR (override any of them on the command line)
BASE_DIR      ?= $(MAKEFILE_DIR)data
WORKDIR       ?= $(BASE_DIR)/workspace
AGENT_DIR     ?= $(BASE_DIR)/agent
CACHE_DIR     ?= $(BASE_DIR)/cache
# nvm is per-platform because the Node binaries differ
NVM_HOST_DIR  ?= $(BASE_DIR)/nvm-$(subst /,-,$(NVM_PLATFORM))

ifeq ($(OS),Windows_NT)
	# Keep default UID/GID values on Windows hosts.
else
	HOST_UID := $(shell id -u)
	HOST_GID := $(shell id -g)
endif

# Mounts shared by run and shell
PI_MOUNTS = \
	-v "$(WORKDIR):/workspace" \
	-v "$(AGENT_DIR):/home/pi/.pi/agent" \
	-v "$(CACHE_DIR):/home/pi/.cache" \
	-v "$(NVM_HOST_DIR):/home/pi/.nvm" \
	-v "$(MODELS_JSON):/home/pi/.pi/agent/models.json:ro" \
	-v "$(SETTINGS_JSON):/home/pi/.pi/agent/settings.json"

xrun xshell: NVM_PLATFORM = $(XBUILD_PLATFORM)

API_URL ?= https://chat-ai.academiccloud.de/v1

# Extra safety & hardening flags for Docker run
DOCKER_RUN_FLAGS ?= \
	--rm \
	-it \
	--init \
	--cap-drop=ALL \
	--security-opt=no-new-privileges:true \
	--pids-limit=512 \
	--memory=8g \
	--cpus=4

.PHONY: help build build-no-cache xbuild xbuild-setup push xpush xpush-setup pull run shell xrun xshell verify clean-nvm clean-cache prepare models

help:
	@echo "Targets:"
	@echo "  make build [IMAGE_TAG=...]        Build $(IMAGE_NAME):<tag>"
	@echo "  make build-no-cache              Build without layer cache"
	@echo "  make xbuild [XBUILD_PLATFORM=linux/arm64]  Cross-build with docker buildx and load locally"
	@echo "  make xbuild-setup                Install binfmt/QEMU for $(XBUILD_ARCH) cross-builds"
	@echo "  make push [IMAGE_TAG=...]         Push $(IMAGE_NAME):<tag> to registry"
	@echo "  make xpush [IMAGE_TAG=...]        Build and push a multi-platform image"
	@echo "  make xpush-setup                 Create the $(XPUSH_BUILDER) Buildx builder"
	@echo "  make pull [IMAGE_TAG=...]         Pull $(IMAGE_NAME):<tag> from registry"
	@echo "  make run [WORKDIR=/path/to/repo] Run pi agent (default workspace: $(WORKDIR))"
	@echo "  make shell [WORKDIR=/path/to/repo] Open a bash shell in the container"
	@echo "  make xrun [XBUILD_PLATFORM=linux/arm64]  Run the cross-built image under emulation"
	@echo "  make xshell [XBUILD_PLATFORM=linux/arm64] Open a shell in the cross-built image"
	@echo "  make verify                      Verify Node, npm, pi, and uv inside container"
	@echo "  make clean-nvm                   Delete the host nvm folder (reseeded from the image on next run)"
	@echo "  make clean-cache                 Delete the host cache folder"
	@echo "  make models [API_TOKEN=...]      List models available at the API endpoint"

build:
	docker build \
		--build-arg UID=$(HOST_UID) \
		--build-arg GID=$(HOST_GID) \
		-t $(IMAGE) .

build-no-cache:
	docker build --no-cache \
		--build-arg UID=$(HOST_UID) \
		--build-arg GID=$(HOST_GID) \
		-t $(IMAGE) .

xbuild:
	docker buildx build \
		--platform $(XBUILD_PLATFORM) \
		--build-arg UID=$(HOST_UID) \
		--build-arg GID=$(HOST_GID) \
		-t $(IMAGE) \
		--load .

xbuild-setup:
	docker run --privileged --rm tonistiigi/binfmt --install $(XBUILD_ARCH)

push:
	docker push $(IMAGE)

xpush-setup:
	docker buildx create --name $(XPUSH_BUILDER) --driver docker-container

xpush:
	docker buildx build \
		--builder $(XPUSH_BUILDER) \
		--platform $(XPUSH_PLATFORMS) \
		--build-arg UID=$(HOST_UID) \
		--build-arg GID=$(HOST_GID) \
		-t $(IMAGE) \
		--push .

pull:
	docker pull --platform $(NATIVE_PLATFORM) $(IMAGE)

# Create host folders as the current user (so they are not root-owned) and
# seed the nvm folder from the image on first use.
prepare:
	@test -f "$(MODELS_JSON)"   || { echo "Missing $(MODELS_JSON)"   >&2; exit 1; }
	@test -f "$(SETTINGS_JSON)" || { echo "Missing $(SETTINGS_JSON)" >&2; exit 1; }
	@mkdir -p "$(WORKDIR)" "$(AGENT_DIR)" "$(CACHE_DIR)" "$(NVM_HOST_DIR)"
	@[ -e "$(AGENT_DIR)/models.json" ]   || : > "$(AGENT_DIR)/models.json"
	@[ -e "$(AGENT_DIR)/settings.json" ] || : > "$(AGENT_DIR)/settings.json"
	@if [ -z "$$(ls -A "$(NVM_HOST_DIR)" 2>/dev/null)" ]; then \
		echo "Seeding $(NVM_HOST_DIR) from $(IMAGE) ..." >&2; \
		docker run --rm --platform $(NVM_PLATFORM) \
			--entrypoint cp \
			-v "$(NVM_HOST_DIR):/seed" \
			$(IMAGE) -a /home/pi/.nvm/. /seed/ || exit 1; \
	fi

run: prepare
	docker run --platform $(NATIVE_PLATFORM) $(DOCKER_RUN_FLAGS) $(PI_MOUNTS) $(IMAGE)

shell: prepare
	docker run --platform $(NATIVE_PLATFORM) $(DOCKER_RUN_FLAGS) --entrypoint /bin/bash $(PI_MOUNTS) $(IMAGE)

xrun: prepare
	docker run --platform $(XBUILD_PLATFORM) $(DOCKER_RUN_FLAGS) $(PI_MOUNTS) $(IMAGE)

xshell: prepare
	docker run --platform $(XBUILD_PLATFORM) $(DOCKER_RUN_FLAGS) --entrypoint /bin/bash $(PI_MOUNTS) $(IMAGE)

verify:
	docker run --platform $(NATIVE_PLATFORM) --rm --entrypoint /bin/bash $(IMAGE) -c '\
		export PATH="/home/pi/.local/bin:$$PATH" && \
		export NVM_DIR="/home/pi/.nvm" && \
		[ -s "$$NVM_DIR/nvm.sh" ] && . "$$NVM_DIR/nvm.sh" && \
		node -v && npm -v && pi --version && uv --version'

# Remove the host nvm folder so it is reseeded from a newer image
clean-nvm:
	rm -rf "$(NVM_HOST_DIR)"

clean-cache:
	rm -rf "$(CACHE_DIR)"

models:
	@docker run --platform $(NATIVE_PLATFORM) $(DOCKER_RUN_FLAGS) \
		--entrypoint /bin/bash \
		-e API_URL="$(API_URL)" \
		-e API_TOKEN \
		$(IMAGE) -c '\
		if [ -z "$$API_TOKEN" ]; then read -r -s -p "API token: " API_TOKEN; echo; fi; \
		resp=$$(curl -sS --fail-with-body "$$API_URL/models" \
			-H "Authorization: Bearer $$API_TOKEN") || { echo "$$resp" >&2; exit 1; }; \
		echo "$$resp" | jq -r ".data[].id"'

