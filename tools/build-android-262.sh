#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BASE="$ROOT/build/26.1.2-baseline"
WORK="$ROOT/build/262-port"
PROJECT="$WORK/project"

echo "==> Recovering the official 26.1.2 source baseline..."
bash "$ROOT/tools/recover-2612-baseline.sh"

rm -rf "$PROJECT"
mkdir -p "$PROJECT/src/main/java/net" "$PROJECT/src/main/resources/META-INF/jars"

echo "==> Assembling the 26.1.2 source tree as a 26.2 migration workspace..."
cp -a "$ROOT/src/main/java/net/vulkanmod" "$PROJECT/src/main/java/net/"
cp -a "$BASE/upstream-jar/assets" "$PROJECT/src/main/resources/"
cp "$BASE/upstream-jar/vulkanmod.mixins.json" "$PROJECT/src/main/resources/"
cp "$BASE/upstream-jar/vulkanmod.accesswidener" "$PROJECT/src/main/resources/"
cp "$BASE/upstream-jar/fabric.mod.json" "$PROJECT/src/main/resources/"
cp "$BASE/upstream-jar/LICENSE_VulkanMod" "$PROJECT/LICENSE"
cp -a "$BASE/upstream-jar/META-INF/jars/." "$PROJECT/src/main/resources/META-INF/jars/"

mkdir -p "$PROJECT/src/main/java/net/vulkanmod/android"
cp -a "$ROOT/android/patches/26.1.2/src/net/vulkanmod/android/." "$PROJECT/src/main/java/net/vulkanmod/android/"
cp "$ROOT/android/patches/26.1.2/resources/vulkanmod.android.mixins.json" "$PROJECT/src/main/resources/"

python3 - "$PROJECT/src/main/resources/fabric.mod.json" <<'PY'
import json, pathlib, sys
path = pathlib.Path(sys.argv[1])
data = json.loads(path.read_text())
data["version"] = "${version}"
depends = data.setdefault("depends", {})
depends["fabricloader"] = ">=0.19.5"
depends["minecraft"] = "26.2"
depends["fabric-api"] = "*"
mixins = data.setdefault("mixins", [])
for name in ("vulkanmod.mixins.json", "vulkanmod.android.mixins.json"):
    if name not in mixins:
        mixins.append(name)
data["jars"] = [
    item for item in data.get("jars", [])
    if item.get("file", "").startswith("META-INF/jars/lwjgl-")
]
path.write_text(json.dumps(data, indent=2) + "\n")
PY

echo "==> Applying verified Minecraft/Fabric 26.2 source-package migrations..."
python3 - "$PROJECT/src/main/java" <<'PY'
import pathlib, sys
root = pathlib.Path(sys.argv[1])
replacements = {
    "net.fabricmc.fabric.api.renderer.v1": "net.fabricmc.fabric.api.client.renderer.v1",
    "net.minecraft.client.renderer.block.model.BlockModelPart": "net.minecraft.client.renderer.block.dispatch.BlockStateModelPart",
    "net.minecraft.client.renderer.block.model.BlockStateModel": "net.minecraft.client.renderer.block.dispatch.BlockStateModel",
    "net.minecraft.client.renderer.block.model.BakedQuad": "net.minecraft.client.resources.model.geometry.BakedQuad",
    "net.minecraft.world.level.BlockAndTintGetter": "net.minecraft.client.renderer.block.BlockAndTintGetter",
}
changed = []
for path in root.rglob("*.java"):
    original = path.read_text()
    updated = original
    for old, new in replacements.items():
        updated = updated.replace(old, new)
    if updated != original:
        path.write_text(updated)
        changed.append(path.relative_to(root).as_posix())
print(f"Updated {len(changed)} Java files")
for path in changed:
    print("MIGRATED=" + path)
PY

cat > "$PROJECT/settings.gradle" <<'EOF'
pluginManagement {
    repositories {
        maven {
            name = "Fabric"
            url = "https://maven.fabricmc.net/"
        }
        mavenCentral()
        gradlePluginPortal()
    }
}
EOF

cat > "$PROJECT/gradle.properties" <<'EOF'
org.gradle.jvmargs=-Xmx4G -Dfile.encoding=UTF-8
org.gradle.parallel=true
minecraft_version=26.2
loader_version=0.19.5
fabric_version=0.161.2+26.2
lwjgl_version=3.4.1
mod_version=0.6.9-dev.3+26.2-android
maven_group=net.vulkanmod
archives_base_name=VulkanMod-Android
EOF

cat > "$PROJECT/build.gradle" <<'EOF'
plugins {
    id 'net.fabricmc.fabric-loom' version '1.18.2'
}

version = project.mod_version
group = project.maven_group

base {
    archivesName = project.archives_base_name
}

repositories {
    mavenCentral()
    maven {
        name = "Fabric"
        url = "https://maven.fabricmc.net/"
    }
}

loom {
    accessWidenerPath = file("src/main/resources/vulkanmod.accesswidener")
}

dependencies {
    minecraft "com.mojang:minecraft:${project.minecraft_version}"
    add("implementation", "net.fabricmc:fabric-loader:${project.loader_version}")

    ext.includeModule = { name ->
        def module = fabricApi.module(name, project.fabric_version)
        add("implementation", module)
        add("include", module)
    }

    includeModule("fabric-api-base")
    includeModule("fabric-resource-loader-v0")
    includeModule("fabric-resource-loader-v1")
    includeModule("fabric-rendering-v1")
    includeModule("fabric-renderer-api-v1")
    includeModule("fabric-rendering-fluids-v1")
    includeModule("fabric-block-getter-api-v2")
    includeModule("fabric-lifecycle-events-v1")
    includeModule("fabric-transitive-access-wideners-v1")

    implementation "org.lwjgl:lwjgl:${project.lwjgl_version}"
    implementation "org.lwjgl:lwjgl-vulkan:${project.lwjgl_version}"
    implementation "org.lwjgl:lwjgl-vma:${project.lwjgl_version}"
    implementation "org.lwjgl:lwjgl-shaderc:${project.lwjgl_version}"
    implementation "org.joml:joml:1.10.8"
}

processResources {
    inputs.property "version", project.version
    filesMatching("fabric.mod.json") {
        expand "version": project.version
    }
}

tasks.withType(JavaCompile).configureEach {
    options.release = 25
    options.encoding = "UTF-8"
}

java {
    withSourcesJar()
    sourceCompatibility = JavaVersion.VERSION_25
    targetCompatibility = JavaVersion.VERSION_25
}

jar {
    from("LICENSE") {
        rename { "${it}_${project.base.archivesName.get()}" }
    }
}

tasks.register("dumpMinecraftApi") {
    doLast {
        def cpFiles = configurations.compileClasspath.files
        def cp = cpFiles.collect { it.absolutePath }.join(File.pathSeparator)
        println("=== MINECRAFT_262_API_CLASSPATH ===")
        cpFiles.each { println("CP_ENTRY=" + it.absolutePath) }

        def tokens = ["GpuBuffer", "TextureFormat", "VertexFormat", "IndexType",
                      "MultiBufferSource", "OutlineBufferSource", "SubmitNode",
                      "RenderPipeline", "UniformDescription", "Tesselator",
                      "BufferBuilder", "WindowAccessor", "BrightnessGetter",
                      "GuiElementRenderState", "GuiRenderState", "DepthTestFunction",
                      "BlockColorProvider", "BlockColor", "BlockColors", "BlockAndTintGetter", "LevelRenderState",
                      "LightTexture", "ItemBlockRenderTypes", "BlockModelPart", "ChunkSectionLayer",
                      "BlockStateModel", "BakedQuad", "ItemRenderTypeGetter",
                      "BlockVertexConsumerProvider", "FluidRenderHandlerRegistry",
                      "QuadView", "TerrainRenderContext"]
        cpFiles.findAll { it.isFile() && it.name.endsWith(".jar") }.each { file ->
            try {
                new java.util.zip.ZipFile(file).withCloseable { zip ->
                    zip.entries().each { entry ->
                        if (tokens.any { token -> entry.name.contains(token) }) {
                            println("API_ENTRY=" + file.name + "!/" + entry.name)
                        }
                    }
                }
            } catch (Exception ignored) {}
        }

        def classes = [
            "com.mojang.blaze3d.GpuFormat",
            "com.mojang.blaze3d.PrimitiveTopology",
            "com.mojang.blaze3d.IndexType",
            "com.mojang.blaze3d.buffers.GpuBuffer",
            "com.mojang.blaze3d.buffers.GpuBufferSlice",
            "com.mojang.blaze3d.buffers.GpuBufferSlice\$MappedView",
            "com.mojang.blaze3d.textures.GpuTexture",
            "com.mojang.blaze3d.vertex.VertexFormat",
            "com.mojang.blaze3d.vertex.VertexFormatElement",
            "com.mojang.blaze3d.vertex.VertexFormat\$Builder",
            "com.mojang.blaze3d.GpuFormat\$ComponentType",
            "net.minecraft.client.gui.components.events.GuiEventListener",
            "net.minecraft.client.renderer.rendertype.RenderSetup\$TextureBinding",
            "com.mojang.blaze3d.platform.MonitorManager",
            "com.mojang.blaze3d.vertex.DefaultVertexFormat",
            "com.mojang.blaze3d.pipeline.BindGroupLayout",
            "com.mojang.blaze3d.pipeline.BindGroupLayout\$UniformDescription",
            "com.mojang.blaze3d.pipeline.RenderPipeline",
            "com.mojang.blaze3d.systems.GpuDevice",
            "com.mojang.blaze3d.systems.GpuDeviceBackend",
            "com.mojang.blaze3d.systems.CommandEncoderBackend",
            "com.mojang.blaze3d.systems.RenderPassBackend",
            "com.mojang.blaze3d.systems.CommandEncoder",
            "com.mojang.blaze3d.systems.RenderPass",
            "com.mojang.blaze3d.platform.Window",
            "net.minecraft.client.renderer.LevelRenderer",
            "net.minecraft.client.renderer.SubmitNodeCollector",
            "net.minecraft.client.renderer.OrderedSubmitNodeCollector",
            "net.minecraft.client.renderer.feature.FeatureRenderDispatcher",
            "net.minecraft.client.renderer.rendertype.RenderType",
            "net.minecraft.client.renderer.rendertype.RenderSetup",
            "net.minecraft.client.renderer.RenderBuffers",
            "net.minecraft.client.Minecraft",
            "net.minecraft.client.gui.navigation.FocusNavigationEvent",
            "net.minecraft.client.gui.GuiGraphics",
            "net.minecraft.client.gui.GuiGraphicsExtractor",
            "net.minecraft.client.gui.render.state.GuiElementRenderState",
            "net.minecraft.client.color.block.BlockColor",
            "net.minecraft.client.renderer.LightTexture",
            "net.minecraft.client.renderer.texture.LightTexture",
            "net.minecraft.client.renderer.ItemBlockRenderTypes",
            "net.minecraft.client.renderer.chunk.ChunkSectionLayer",
            "net.minecraft.client.color.block.BlockColors",
            "net.minecraft.client.renderer.block.dispatch.BlockStateModelPart",
            "com.mojang.blaze3d.pipeline.DepthStencilState",
            "com.mojang.blaze3d.pipeline.RenderPassDescriptor",
            "com.mojang.blaze3d.systems.GpuSurfaceBackend",
            "com.mojang.blaze3d.systems.GpuQueryPool",
            "com.mojang.blaze3d.systems.DeviceInfo"
        ]
        classes.each { clazz ->
            println("=== JAVAP " + clazz + " ===")
            def process = new ProcessBuilder("javap", "-classpath", cp, "-p", clazz)
                .redirectErrorStream(true)
                .start()
            process.inputStream.eachLine { println(it) }
            def exitCode = process.waitFor()
            println("JAVAP_EXIT=" + exitCode)
        }
    }
}
EOF

echo "==> Inspecting the Minecraft 26.2 rendering API..."
cd "$PROJECT"
gradle --no-daemon dumpMinecraftApi

echo "==> Running the unobfuscated Minecraft 26.2 build (no mappings/remapping)..."
gradle --no-daemon --stacktrace build

echo "==> Verifying the generated mod JAR..."
python3 - "$PROJECT/build/libs" <<'PY'
import json, pathlib, sys, zipfile
folder = pathlib.Path(sys.argv[1])
jars = [p for p in folder.glob("*.jar") if not p.name.endswith("-sources.jar")]
if len(jars) != 1:
    raise SystemExit(f"Expected one runtime JAR, found {len(jars)}")
with zipfile.ZipFile(jars[0]) as z:
    names = set(z.namelist())
    manifest = json.loads(z.read("fabric.mod.json"))
    required = [
        "net/vulkanmod/android/AndroidSwapChain.class",
        "net/vulkanmod/android/mixin/SwapChainMixin.class",
        "net/vulkanmod/android/mixin/RendererMixin.class",
        "net/vulkanmod/android/mixin/VRenderSystemMixin.class",
        "vulkanmod.android.mixins.json",
    ]
    missing = [name for name in required if name not in names]
    if missing:
        raise SystemExit("Missing Android port classes: " + ", ".join(missing))
    assert manifest["depends"]["minecraft"] == "26.2"
    assert "vulkanmod.android.mixins.json" in manifest["mixins"]
    print(f"Verified {jars[0].name} ({jars[0].stat().st_size} bytes)")
PY

echo "NOTE: This is a compile-stage 26.2 migration artifact. ARM64 Android native libraries and on-device runtime validation are still outstanding."
