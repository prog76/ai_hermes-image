# Hermes Agent container image

This repository builds a minimal gateway image from an upstream Hermes Agent release.

## Publish an image for a Hermes release

1. In **Actions → Build Hermes image → Run workflow**, select the repository ref containing the image recipe (normally `main`) and enter an upstream Hermes release tag, such as `v0.23.4`.
2. The workflow verifies that tag upstream, builds the selected repository ref against it, and publishes the matching GHCR tag.
3. Pull the published image:

   ```sh
   docker pull ghcr.io/prog76/ai_hermes-image:v0.23.4
   ```

The workflow runs only through manual dispatch, verifies the requested upstream tag, and publishes only that matching image tag. It does not publish `latest`.

The image keeps Hermes runtime files baked in under `/opt/hermes` and uses `/opt/data` for persistent state, matching the official Hermes Docker layout. Mount the host's Hermes state directory at `/opt/data` when running the gateway.
