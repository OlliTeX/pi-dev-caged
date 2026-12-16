IMAGE_NAME   ?= ollitex/pi-agent-ubuntu26
IMAGE_TAG    ?= latest
IMAGE        := $(IMAGE_NAME):$(IMAGE_TAG)
XBUILD_PLATFORM ?= linux/arm64
XBUILD_ARCH     := $(notdir $(XBUILD_PLATFORM))
XPUSH_PLATFORMS ?= linux/amd64,linux/arm64
XPUSH_BUILDER   ?= pi-multi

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
NVM_VOL       ?= pi-nvm-$(subst /,-,$(NVM_PLATFORM))
MODELS_JSON   ?= $(CURDIR)/models.json
SETTINGS_JSON ?= $(CURDIR)/settings.json
WORKDIR       ?= $(CURDIR)

ifeq ($(OS),Windows_NT)
	# Keep default UID/GID values on Windows hosts.
else
	HOST_UID := $(shell id -u)
	HOST_GID := $(shell id -g)
endif

# Mounts shared by run and shell
PI_MOUNTS = \
	-v "$(WORKDIR):/workspace" \
	-v "$(AGENT_VOL):/home/pi/.pi/agent" \
	-v "$(UV_CACHE_VOL):/home/pi/.cache/uv" \
	-v "$(NVM_VOL):/home/pi/.nvm" \
	-v "$(MODELS_JSON):/home/pi/.pi/agent/models.json:ro" \
	-v "$(SETTINGS_JSON):/home/pi/.pi/agent/settings.json"

# Pass WORKDIR=/path/to/project on the command line (defaults to current directory)
AGENT_VOL    ?= pi-agent-data
UV_CACHE_VOL ?= pi-uv-cache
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

.PHONY: help build build-no-cache xbuild xbuild-setup push xpush xpush-setup pull run shell xrun xshell verify clean-vol prepare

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
	@echo "  make run WORKDIR=/path/to/repo   Run pi agent mounted at /workspace"
	@echo "  make shell WORKDIR=/path/to/repo Open a bash shell in the container"
	@echo "  make xrun [XBUILD_PLATFORM=linux/arm64]  Run the cross-built image under emulation"
	@echo "  make xshell [XBUILD_PLATFORM=linux/arm64] Open a shell in the cross-built image"
	@echo "  make verify                      Verify Node, npm, pi, and uv inside container"
	@echo "  make clean-vol                   Remove agent, uv, and selected NVM volumes"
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

prepare:
	@test -f "$(MODELS_JSON)"   || { echo "Missing $(MODELS_JSON)"   >&2; exit 1; }
	@test -f "$(SETTINGS_JSON)" || { echo "Missing $(SETTINGS_JSON)" >&2; exit 1; }
	@mkdir -p "$(WORKDIR)"
	@docker volume create $(AGENT_VOL)    >/dev/null
	@docker volume create $(UV_CACHE_VOL) >/dev/null
	@docker volume create $(NVM_VOL)      >/dev/null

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

clean-vol:
	docker volume rm $(AGENT_VOL) $(UV_CACHE_VOL) $(NVM_VOL)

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
