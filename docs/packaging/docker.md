# Container images: `--format docker-distroless`

```sh
dartvel build web-server --format docker-distroless          # this machine's architecture
docker build --platform linux/amd64 build/packages/shop-1.0.0-amd64-distroless
```

The build writes an image **context**, a directory a plain `docker build` turns into an image:

| File | What it is |
|---|---|
| `Dockerfile` | `FROM` the base, `ADD rootfs.tar /`, the user, environment and entrypoint |
| `rootfs.tar` | the application's layer: the files, owned by root, except `/home/app` and (servers) `/data` |
| `.dockerignore` | sends only `rootfs.tar` to the daemon |

The directory is named `<name>-<version>-<arch>-distroless`. It is deterministic: the same inputs give the same bytes.

## Why distroless, and which base

The base is `gcr.io/distroless/cc-debian12`: glibc, `libgcc_s` and `libstdc++`, certificates, no shell, no package manager. It is `cc` and not `base` because the Dartvel CLI's `libdartvel_client.so` links `libgcc_s.so.1`, which only `cc` carries; a Flutter or web-server binary built by Dartvel links no more than that. Debian 12's glibc is 2.36; the CLI needs 2.34 or newer. The base is an `ARG` (`docker build --build-arg BASE=...`), so a registry mirror or a digest-pinned reference can replace it.

Only distroless is written. Alpine and Debian-slim bases need `RUN` steps (a musl compatibility layer, a user account) and are left to a community writer: the same context with another `BASE` is the shape.

## What the image does

- **No `RUN` step.** Nothing is executed while building, so an arm64 image builds on an amd64 machine with no emulation: `docker buildx build --platform linux/arm64` pulls the arm64 base and adds a layer.
- **Non-root.** `USER 10001:10001`, `HOME=/home/app`, `WORKDIR /home/app`. The user is numeric because a layer cannot add an account without replacing the base's `/etc/passwd`; the home directory is owned by 10001 and is mode 0700.
- **No shell.** A self-extracting launcher (the Dartvel CLI release file is a `/bin/sh` stub followed by a gzip tar that unpacks into `~/.cache` on first run) cannot run in an image with no `/bin/sh`. The build unpacks it into `/opt/<name>/`, links `/usr/bin/<name>` to the extracted program and makes that program the entrypoint. A plain executable (a `web-server` binary) is the entrypoint as it is.
- **Wrong architecture refused.** Every ELF file in the layer is read; an image labelled `arm64` holding an x86-64 program is refused, naming the file, because it would build, push and fail on every arm64 host.
- **Labels.** `org.opencontainers.image.title`, `.description`, `.version`, `.licenses`, `.url`, and `.source` and `.revision` when given.

### A server

A `web-server` binary listens on `DARTVEL_PORT` (set to 8080) on every address, keeps its data under `DARTVEL_DATA_DIR` (`/data`, a `VOLUME`, owned by the image's user), and the image `EXPOSE`s 8080.

There is **no `HEALTHCHECK`**. A health check is a command run inside the container, and the image has no shell, `wget` or `curl`; the Dartvel binary has no health subcommand. The server answers `GET /api/health` with `200 ok`; the path is the app's `apiBasePath` plus `/health` and is recorded as the `dev.dartvel.health-path` label. Probe it from outside: Kubernetes `httpGet`, a load balancer, or Compose with a sidecar.

### A graphical application

Refused. An image has no display for a window; build the app as `deb`, `rpm`, `snap`, `appimage` or `flatpak`, or build its `web-server` target for an image.

## Several architectures

Build each architecture's context on a machine that can make that architecture's binaries (`dartvel build` does not cross-compile a Flutter or server binary), then:

```sh
tool/linux-packages/publish_image.sh 3.50.4 build/packages
```

It runs `docker buildx build --platform linux/<arch> --push` once per architecture under an architecture tag, then `docker buildx imagetools create` joins them into `<version>` and `latest`. `--dry-run` prints the commands.

`docker buildx` is a plugin the Docker engine package does not always include (it is absent on this server's Ubuntu `docker.io`; a user-level copy is `~/.docker/cli-plugins/docker-buildx`). Without it the old builder cannot build a foreign-platform image from a Dockerfile at all.

## Registry

The Dartvel CLI image is public: `ghcr.io/danroyal001/dartvel`. An application's image is private by default: a package pushed to a registry for the first time is private, and the CLI's image is made public once, in the package settings. Pushing needs a GitHub token with `write:packages` and `docker login ghcr.io`.

## What is verified

On this server (amd64, Docker 29.1.3, BuildKit through buildx 0.39.1, `docker build` classic builder), with the real Dartvel CLI v3.50.4 release file:

- amd64: built with `docker build` and with `docker buildx build`; `docker run dartvel:3.50.4 --version` printed `Dartvel CLI: 3.50.4` as uid 10001, also with `--read-only` and as `--user 0`; `doctor` runs; `--entrypoint /bin/sh` fails (no shell). Image 82.2 MB on disk, 22.1 MB compressed content (the base is 37 MB).
- arm64: an image with an aarch64 launcher builds with `docker buildx build --platform linux/arm64` on this amd64 machine with no emulation, and inspects as `arm64`. **It was not run**: there is no qemu here.
- The published `dartvel-linux-arm64` of v3.50.4 is refused: its `bin/dartvel` launcher is an x86-64 program. That release asset is broken for arm64 hosts whatever the package format; it needs rebuilding on arm64.
- Not verified: a real `web-server` binary in an image (the Dockerfile for a server is covered by tests of its text and layer ownership only), a push to any registry.
