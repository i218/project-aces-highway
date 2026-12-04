package aces.w900;

import java.lang.reflect.Field;
import java.lang.reflect.Method;
import java.util.Optional;
import me.zed_0xff.zombie_buddy.Patch;
import org.joml.Matrix4f;
import org.joml.Vector3f;
import zombie.core.skinnedmodel.model.ModelSlotRenderData;
import zombie.vehicles.BaseVehicle;

@Patch(className = "viewpoint.models.VehicleCapture", methodName = "placed", strictMatch = true)
public final class PatchViewpointTrailerFrame {
    private record Renderer(Field scene, Field placement, Method round, boolean indexed) {}

    private static final ClassValue<Optional<Renderer>> RENDERER = new ClassValue<>() {
        @Override protected Optional<Renderer> computeValue(Class<?> frame) {
            try {
                var scene = frame.getField("scene");
                var loader = frame.getClassLoader();
                var placement = Class.forName("viewpoint.models.VehicleCapture", false, loader).getDeclaredField("place");
                var torches = Class.forName("viewpoint.light.Torches", false, loader);
                if (!placement.trySetAccessible()) return Optional.empty();
                Method round;
                boolean indexed;
                try {
                    round = torches.getDeclaredMethod("round", scene.getType(), float.class, float.class, float.class,
                        float.class, float.class, float.class, float.class, int.class);
                    indexed = true;
                } catch (NoSuchMethodException olderViewpoint) {
                    round = torches.getDeclaredMethod("round", scene.getType(), float.class, float.class, float.class,
                        float.class, float.class, float.class, float.class);
                    indexed = false;
                }
                return round.trySetAccessible() ? Optional.of(new Renderer(scene, placement, round, indexed)) : Optional.empty();
            } catch (ReflectiveOperationException unavailable) {
                return Optional.empty();
            }
        }
    };

    @Patch.OnExit
    public static void placed(@Patch.Argument(0) Object frame, @Patch.Argument(1) ModelSlotRenderData slot,
                              @Patch.Argument(2) BaseVehicle trailer) {
        capture(frame, slot, trailer);
    }

    public static void capture(Object frame, ModelSlotRenderData slot, BaseVehicle trailer) {
        if (!AircraftRoadCargo.supports(trailer, 0) || slot.modelData.isEmpty()) return;
        var root = slot.modelData.getFirst();
        if (root.xfrm == null || !root.xfrm.isFinite()) return;
        if (trailer.getVehicleTowedBy() == null) return;
        boolean markers = false, stops = false;
        for (var part : slot.modelData) {
            if (part.modelInstance == null || part.modelInstance.modelScript == null) continue;
            String name = part.modelInstance.modelScript.getName();
            markers |= "AcesW900AircraftDeckMarkers".equals(name) || "AcesW900ExtendedDeckMarkers".equals(name);
            stops |= "AcesW900AircraftDeckStops".equals(name) || "AcesW900ExtendedDeckStops".equals(name);
        }
        if (!markers && !stops) return;
        var renderer = RENDERER.get(frame.getClass()).orElse(null);
        if (renderer == null) return;
        try {
            var scene = renderer.scene.get(frame);
            var pose = new Matrix4f((Matrix4f) renderer.placement.get(null)).mul(root.xfrm);
            float width = AircraftRoadCargo.extendedDeck(trailer) ? 1.2f : 1f;
            var point = new Vector3f();
            for (int side = -1; side <= 1; side += 2) {
                var rear = pose.transformPosition(side * (stops ? 1.33f : 1.54f) * width, .217f, -6.898f, point);
                if (!light(renderer, scene, rear, stops ? 2.4f : 1.55f, stops ? .87f : .43f, .045f, .025f)) return;
            }
            if (markers) {
                for (int side = -1; side <= 1; side += 2) {
                    var flank = pose.transformPosition(side * 1.817f * width, .274f, -3.15f, point);
                    if (!light(renderer, scene, flank, 1.35f, .46f, .20f, .035f)) return;
                }
            }
        } catch (ReflectiveOperationException unavailable) {
            // Tile lighting remains available if the optional renderer changes its API.
        }
    }

    private static boolean light(Renderer renderer, Object scene, Vector3f point, float radius,
                                 float red, float green, float blue) throws ReflectiveOperationException {
        if (!point.isFinite()) return true;
        return Boolean.TRUE.equals(renderer.indexed
            ? renderer.round.invoke(null, scene, point.x, point.y, point.z, radius, red, green, blue, -1)
            : renderer.round.invoke(null, scene, point.x, point.y, point.z, radius, red, green, blue));
    }
}
