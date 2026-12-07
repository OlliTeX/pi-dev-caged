IMAGE_NAME   ?= ollitex/pi-agent-ubuntu26
IMAGE_TAG    ?= latest
IMAGE        := $(IMAGE_NAME):$(IMAGE_TAG)

HOST_UID     := $(shell id -u)
HOST_GID     := $(shell id -g)

# Pass WORKDIR=/path/to/project on the command line (defaults to current directory)
WORKDIR      ?= $(PWD)
AGENT_VOL    ?= pi-agent-data
UV_CACHE_VOL ?= pi-uv-cache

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

.PHONY: help build build-no-cache push pull run shell verify clean-vol

help:
	@echo "Targets:"
	@echo "  make build [IMAGE_TAG=...]        Build $(IMAGE_NAME):<tag>"
	@echo "  make build-no-cache              Build without layer cache"
	@echo "  make push [IMAGE_TAG=...]         Push $(IMAGE_NAME):<tag> to registry"
	@echo "  make pull [IMAGE_TAG=...]         Pull $(IMAGE_NAME):<tag> from registry"
	@echo "  make run WORKDIR=/path/to/repo   Run pi agent mounted at /workspace"
	@echo "  make shell WORKDIR=/path/to/repo Open a bash shell in the container"
	@echo "  make verify                      Verify Node, npm, pi, and uv inside container"
	@echo "  make clean-vol                   Remove persistent pi agent and uv volumes"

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

push:
	docker push $(IMAGE)

pull:
	docker pull $(IMAGE)

run:
	@mkdir -p "$(WORKDIR)"
	@docker volume create $(AGENT_VOL) >/dev/null
	@docker volume create $(UV_CACHE_VOL) >/dev/null
	docker run $(DOCKER_RUN_FLAGS) \
		-v "$(WORKDIR):/workspace" \
		-v "$(AGENT_VOL):/home/pi/.pi/agent" \
		-v "$(UV_CACHE_VOL):/home/pi/.cache/uv" \
		$(IMAGE)

shell:
	@mkdir -p "$(WORKDIR)"
	@docker volume create $(AGENT_VOL) >/dev/null
	@docker volume create $(UV_CACHE_VOL) >/dev/null
	docker run $(DOCKER_RUN_FLAGS) \
		--entrypoint /bin/bash \
		-v "$(WORKDIR):/workspace" \
		-v "$(AGENT_VOL):/home/pi/.pi/agent" \
		-v "$(UV_CACHE_VOL):/home/pi/.cache/uv" \
		$(IMAGE)

verify:
	docker run --rm --entrypoint /bin/bash $(IMAGE) -c '\
		export PATH="/home/pi/.local/bin:$$PATH" && \
		export NVM_DIR="/home/pi/.nvm" && \
		[ -s "$$NVM_DIR/nvm.sh" ] && . "$$NVM_DIR/nvm.sh" && \
		node -v && npm -v && pi --version && uv --version'

clean-vol:
	docker volume rm $(AGENT_VOL) $(UV_CACHE_VOL)
