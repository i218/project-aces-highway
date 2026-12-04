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
        String name = texture.getName();
        if (name == null) return;
        int slash = Math.max(name.lastIndexOf('/'), name.lastIndexOf('\\'));
        String file = name.substring(slash + 1);
        if ("AcesW900DeckBody".equalsIgnoreCase(file) || "AcesW900DeckBody.png".equalsIgnoreCase(file))
            flags |= SOLID;
    }
}
