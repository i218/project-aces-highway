package aces.w900;

import java.lang.reflect.Field;
import java.util.Optional;
import me.zed_0xff.zombie_buddy.Patch;
import zombie.core.textures.Texture;

@Patch(className = "viewpoint.render.ModelDraws", methodName = "light", strictMatch = true)
public final class PatchViewpointLampLight {
    private static final ClassValue<Optional<Field>> TEXTURES = new ClassValue<>() {
        @Override protected Optional<Field> computeValue(Class<?> type) {
            try {
                Field field = type.getDeclaredField("textures");
                return field.trySetAccessible() ? Optional.of(field) : Optional.empty();
            } catch (ReflectiveOperationException unavailable) {
                return Optional.empty();
            }
        }
    };

    public static boolean isLamp(Object draws, int index) {
        var field = TEXTURES.get(draws.getClass());
        if (field.isEmpty()) return false;
        try {
            Texture[] textures = (Texture[]) field.get().get(draws);
            return index >= 0 && index < textures.length && PatchViewpointDeckClear.usesTexture(textures[index], "AcesW900Lamps");
        } catch (IllegalAccessException unavailable) {
            return false;
        }
    }

    @Patch.OnEnter
    public static void enter(@Patch.This Object draws, @Patch.Argument(0) int index,
                             @Patch.Argument(value = 1, readOnly = false) float r,
                             @Patch.Argument(value = 2, readOnly = false) float g,
                             @Patch.Argument(value = 3, readOnly = false) float b,
                             @Patch.Argument(value = 4, readOnly = false) float brightness) {
        if (isLamp(draws, index)) {
            r = g = b = brightness = 1f;
        }
    }
}
