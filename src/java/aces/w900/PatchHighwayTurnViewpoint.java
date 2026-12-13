package aces.w900;

import java.lang.reflect.Field;
import java.util.Optional;
import me.zed_0xff.zombie_buddy.Patch;
import zombie.characters.IsoPlayer;

@Patch(className = "viewpoint.render.WorldRenderer", methodName = "begin", strictMatch = true)
public final class PatchHighwayTurnViewpoint {
    private static final HighwayTurnTrace.Track TRACK = new HighwayTurnTrace.Track();
    private static final ClassValue<Optional<Field>> ORIGIN_Y = new ClassValue<>() {
        @Override
        protected Optional<Field> computeValue(Class<?> sceneType) {
            try {
                return Optional.of(sceneType.getField("originY"));
            } catch (NoSuchFieldException missing) {
                return Optional.empty();
            }
        }
    };

    @Patch.OnEnter
    public static void enter(@Patch.Argument(0) Object scene, @Patch.Argument(1) long frame,
                             @Patch.Argument(5) float eyeY) {
        capture(scene, frame, eyeY);
    }

    public static void capture(Object scene, long frame, float eyeY) {
        if (!HighwayTurnTrace.enabled() || scene == null) return;
        // The draw callback runs on the renderer thread, which has no player singleton of its own.
        var player = IsoPlayer.players[0];
        if (player == null || player.getVehicle() == null) return;
        var field = ORIGIN_Y.get(scene.getClass()).orElse(null);
        double cameraZ = Double.NaN;
        if (field != null) {
            try {
                cameraZ = HighwayTurnTrace.viewpointHeight(field.getDouble(scene), eyeY);
            } catch (IllegalAccessException | IllegalArgumentException unavailable) {
                // Keep the player/cell trace if an optional Viewpoint field changes type.
            }
        }
        TRACK.sample("viewpoint", frame, player, cameraZ);
    }
}
