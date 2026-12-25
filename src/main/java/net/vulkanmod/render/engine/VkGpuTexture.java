package net.vulkanmod.render.engine;

import com.mojang.blaze3d.GpuFormat;
import com.mojang.blaze3d.opengl.GlStateManager;
import com.mojang.blaze3d.opengl.GlTexture;
import com.mojang.blaze3d.systems.RenderSystem;
import com.mojang.blaze3d.textures.GpuTexture;
import it.unimi.dsi.fastutil.ints.*;
import it.unimi.dsi.fastutil.objects.Reference2ReferenceOpenHashMap;
import net.fabricmc.api.EnvType;
import net.fabricmc.api.Environment;
import net.vulkanmod.gl.VkGlTexture;
import net.vulkanmod.vulkan.texture.VulkanImage;
import org.jetbrains.annotations.Nullable;
import org.lwjgl.vulkan.VK10;

@Environment(EnvType.CLIENT)
public class VkGpuTexture extends GlTexture {
    private static final Reference2ReferenceOpenHashMap<GlTexture, VkGpuTexture> glToVkMap = new Reference2ReferenceOpenHashMap<>();

    protected VkGlTexture glTexture;
    protected final int id;
    private final Int2ReferenceMap<VkFbo> fboCache = new Int2ReferenceOpenHashMap<>();
    protected boolean closed;

    VkTextureView fboView;
    boolean needsClear = false;
    int clearColor = 0;
    float depthClearValue = 1.0f;

    protected VkGpuTexture(int usage, String string, GpuFormat textureFormat, int width, int height, int layers, int mipLevel, int id, VkGlTexture glTexture) {
        super(usage, string, textureFormat, width, height, layers, mipLevel, id);
        this.id = id;
        this.glTexture = glTexture;
    }

    @Override
    public void close() {
        if (!this.closed) {
            this.closed = true;
            GlStateManager._deleteTexture(this.id);
        }
    }

    @Override
    public boolean isClosed() {
        return this.closed;
    }

    public int glId() {
        return this.id;
    }

    public void setClearColor(int clearColor) {
        this.needsClear = true;
        this.clearColor = clearColor;
    }

    public void setDepthClearValue(float depthClearValue) {
        this.needsClear = true;
        this.depthClearValue = depthClearValue;
    }

    public boolean needsClear() {
        return needsClear;
    }

    public VkFbo getFbo(@Nullable GpuTexture depthAttachment) {
        int depthAttachmentId = depthAttachment == null ? 0 : ((VkGpuTexture)depthAttachment).id;

        if (this.fboView == null) {
            VkGpuDevice gpuDevice = (VkGpuDevice) RenderSystem.getDevice();
            this.fboView = (VkTextureView) gpuDevice.createTextureView(this, 0, this.getMipLevels());
        }

        return this.fboCache.computeIfAbsent(depthAttachmentId, j -> new VkFbo(this.fboView, (VkGpuTexture) depthAttachment));
    }

    public VulkanImage getVulkanImage() {
        return glTexture.getVulkanImage();
    }

    public static VkGpuTexture fromGlTexture(GlTexture glTexture) {
        return glToVkMap.computeIfAbsent(glTexture, glTexture1 -> {
            var name = glTexture.getLabel();
            int id = glTexture.glId();
            VkGlTexture vglTexture = VkGlTexture.getTexture(id);
            VkGpuTexture gpuTexture = new VkGpuTexture(0, name, glTexture.getFormat(),
                                                       glTexture.getWidth(0), glTexture.getHeight(0),
                                                       1, glTexture.getMipLevels(),
                                                       glTexture.glId(), vglTexture);

            return gpuTexture;
        });
    }

    public static GpuFormat textureFormat(int format) {
        return switch (format) {
            case VK10.VK_FORMAT_R8G8B8A8_UNORM, VK10.VK_FORMAT_B8G8R8A8_UNORM, VK10.VK_FORMAT_R8G8B8A8_SRGB -> GpuFormat.RGBA8_UNORM;
            case VK10.VK_FORMAT_R8_UNORM -> GpuFormat.R8_UNORM;
            case VK10.VK_FORMAT_D32_SFLOAT -> GpuFormat.D32_FLOAT;
            default -> null;
        };
    }

    public static int vkFormat(GpuFormat textureFormat) {
        return switch (textureFormat) {
            case RGBA8_UNORM -> VK10.VK_FORMAT_R8G8B8A8_UNORM;
            case R8_UNORM -> VK10.VK_FORMAT_R8_UNORM;
            case R8_SINT -> VK10.VK_FORMAT_R8_SINT;
            case D32_FLOAT -> VK10.VK_FORMAT_D32_SFLOAT;
        };
    }

    public static int vkImageViewType(int usage) {
        int viewType;
        if ((usage & GpuTexture.USAGE_CUBEMAP_COMPATIBLE) != 0) {
            viewType = VK10.VK_IMAGE_VIEW_TYPE_CUBE;
        }
        else {
            viewType = VK10.VK_IMAGE_VIEW_TYPE_2D;
        }

        return viewType;
    }
}

