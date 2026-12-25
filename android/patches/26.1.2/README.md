# Android patch for VulkanMod 0.6.8+26.1.2

This patch is based on the Android pre-rotation implementation maintained in Endiq-jar/VulkanMod-Android, adapted as an isolated version-specific patch.

## Target API surface verified against the official 0.6.8+26.1.2 JAR

- `net.vulkanmod.vulkan.framebuffer.SwapChain#createSwapChain` calls `VkSwapchainCreateInfoKHR.preTransform(int)`.
- `net.vulkanmod.vulkan.Renderer#beginFrame` calls `vkAcquireNextImageKHR`.
- `net.vulkanmod.vulkan.Renderer#submitFrame` calls `vkQueuePresentKHR`.
- `net.vulkanmod.vulkan.VRenderSystem#applyProjectionMatrix(Matrix4f)` writes to the public `projectionMatrix` buffer.
- `DeviceManager.physicalDevice` is public and available for surface-capability queries.

The patch provides optional surface pre-rotation and suppresses `VK_SUBOPTIMAL_KHR` only while pre-rotation is active. It falls back to the compositor transform if identity transforms are unsupported.

## Current limits

- This is an intermediate 26.1.2 compatibility patch, not the final Minecraft 26.2 port.
- The native ARM64 Android libraries are not included in this patch yet.
- Successful compilation does not establish runtime compatibility with a launcher or GPU.
- Redmi 13C Vulkan capabilities and runtime behavior still require device-side verification.
