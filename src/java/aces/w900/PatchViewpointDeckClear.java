package aces.w900;

import me.zed_0xff.zombie_buddy.Patch;
import zombie.core.textures.Texture;

/** Keeps the Highway deck solid in Viewpoint's first-person camera. */
@Patch(className = "viewpoint.render.ModelDraws", methodName = "add", strictMatch = true)
public final class PatchViewpointDeckClear {
    // ModelDraws.SOLID in Viewpoint's model vertex attributes.
    private static final int SOLID = 128;

    @Patch.OnEnter
    public static void enter(@Patch.Argument(2) Texture texture,
                             @Patch.Argument(value = 7, readOnly = false) int flags) {
        if (texture == null) return;
        if (usesTexture(texture, "AcesW900DeckBody") || usesTexture(texture, "AcesW900Lamps")
            || usesTexture(texture, "AcesW900CoveredF16") || usesTexture(texture, "AcesW900PackedCargo"))
            flags |= SOLID;
    }

    public static boolean usesTexture(Texture texture, String stem) {
        String name = texture == null ? null : texture.getName();
        if (name == null) return false;
        int slash = Math.max(name.lastIndexOf('/'), name.lastIndexOf('\\'));
        String file = name.substring(slash + 1);
        return stem.equalsIgnoreCase(file) || (stem + ".png").equalsIgnoreCase(file);
    }
}
