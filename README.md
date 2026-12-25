# VulkanMod — Redmi 13C / Android port

This fork targets **Minecraft Java Edition 26.2** and Android ARM64, with the Xiaomi Redmi 13C (device codename `gale`) as the primary validation device.

It is based directly on [xCollateral/VulkanMod](https://github.com/xCollateral/VulkanMod). The upstream renderer remains the core; Android-specific surface, swapchain, and native-library support is maintained in this fork.

## Target

- Minecraft: 26.2 only
- Runtime platform: Android ARM64
- Primary device: Xiaomi Redmi 13C (`gale`)
- Mod loader: Fabric
- Java: 25
- Vulkan: the device driver must expose the Vulkan features required by the renderer

## Build

Use JDK 25 and the included Gradle wrapper.

Download the pinned Android ARM64 native libraries, then build:

```bash
bash android/download-natives.sh
./gradlew build
```

The output JAR is written to `build/libs/`. The Android native libraries are bundled into the JAR under `linux/arm64/`, matching the LWJGL native lookup layout used by Android launchers.

GitHub Actions performs the native download and build automatically.

## Android implementation

The Android layer currently contains swapchain pre-rotation handling and renderer mixins. This is not yet a claim of runtime compatibility: the remaining Minecraft 26.2 renderer/API port and on-device validation must pass before a release is considered usable.

## Credits and license

- Original renderer: [xCollateral/VulkanMod](https://github.com/xCollateral/VulkanMod)
- Android swapchain reference implementation: [Endiq-jar/VulkanMod-Android](https://github.com/Endiq-jar/VulkanMod-Android)
- This project retains the upstream LGPL-3.0 license. Android native binaries are fetched from a pinned upstream Android-port commit and verified against their Git blob hashes.
