package net.vulkanmod.render.chunk.build.color;

import it.unimi.dsi.fastutil.objects.Reference2ReferenceOpenHashMap;
import net.minecraft.client.color.block.BlockColorProvider;
import net.minecraft.world.level.block.Block;

public class BlockColorProviderRegistry {

	private final Reference2ReferenceOpenHashMap<Block, BlockColorProvider> map = new Reference2ReferenceOpenHashMap<>();

	public void register(BlockColorProvider blockColor, Block... blocks) {
		for (Block block : blocks) {
			this.map.put(block, blockColor);
		}
	}

	public BlockColorProvider getBlockColorProvider(Block block) {
		return this.map.get(block);
	}

}
