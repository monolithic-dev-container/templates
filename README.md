# monolithic-dev-container/templates

[Dev Container Templates](https://containers.dev/implementors/templates/) for the Monolithic Dev Container base image (`ghcr.io/monolithic-dev-container/base`) and its [Features](https://github.com/monolithic-dev-container/features). A Template is a starting point that is copied into a repository once; after that, the copy belongs to that repository.

## Templates

| Template | What it sets up |
| --- | --- |
| [`mdc`](src/mdc) | A Docker Compose Dev Container in two layers: the base image plus Features (built on each machine by default, or built by CI and pulled), and a thin layer that maps the container user to the host user. Works from VS Code, from a Linux VM with plain `docker compose` (`bin/dc`), and gives CI a prebuilt image for Kubernetes Pods. See [`src/mdc/.devcontainer/README.md`](src/mdc/.devcontainer/README.md). |

## Using a Template

In the root of the repository to set up:

```bash
devcontainer templates apply --workspace-folder . --template-id ghcr.io/monolithic-dev-container/templates/mdc
```

The files land in `.devcontainer/`, `bin/`, `workloads/` and `.github/workflows/`. Commit them; from then on they are yours to change. Fixes to the base image and the Features still reach you through the digest and versions in `.devcontainer/image/devcontainer.json`.

## Tests

`.github/workflows/test.yml` lays out each Template as a new repository would get it and runs it on amd64 and arm64: the local build and a prebuilt image with the Template's own verify script, then the Linux VM sequence. `release.yml` publishes to GHCR only after the forbidden-word check and the tests pass.

## License

MIT License. See [LICENSE](LICENSE).
