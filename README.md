# Hermes Agent container image

This repository builds a minimal gateway image from an upstream Hermes Agent release.

## Publish an image for a Hermes release

1. Create a Git tag in this repository whose name exactly matches an upstream Hermes release tag, such as `v0.23.4`.
2. In **Actions → Build Hermes image → Run workflow**, select that tag in the ref selector and run the workflow.
3. Pull the published image:

   ```sh
   docker pull ghcr.io/prog76/ai_hermes-image:v0.23.4
   ```

The workflow runs only through manual dispatch, requires a tag ref, verifies that the same tag exists upstream, and publishes only that matching image tag. It does not publish `latest`.

The image keeps Hermes runtime files baked in under `/opt/hermes` and uses `/opt/data` for persistent state, matching the official Hermes Docker layout. Mount the host's Hermes state directory at `/opt/data` when running the gateway.
