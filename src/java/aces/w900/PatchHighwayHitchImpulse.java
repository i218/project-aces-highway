package aces.w900;

import me.zed_0xff.zombie_buddy.Patch;
import zombie.vehicles.VehicleManager;

@Patch(className = "zombie.core.physics.Bullet", methodName = "onVehicleConstraintImpulse", strictMatch = true)
public final class PatchHighwayHitchImpulse {
    @Patch.OnEnter
    public static void enter(@Patch.Argument(0) int constraint, @Patch.Argument(1) int tractorId,
                             @Patch.Argument(2) int trailerId, @Patch.Argument(value = 3, readOnly = false) float impulse) {
        var manager = VehicleManager.instance;
        if (impulse < 1500f || manager == null) return;
        var tractor = manager.getVehicleByID((short) tractorId);
        var trailer = manager.getVehicleByID((short) trailerId);
        if (tractor == null || trailer == null || tractor.constraintTowing != constraint
                || tractor.getVehicleTowing() != trailer) return;
        String script = trailer.getScriptName();
        if (!"Base.AcesW900AircraftTrailer".equals(script)
                && !"Base.AcesW900AircraftTrailerExtended".equals(script)) return;
        if (tractor.getUpVectorDot() > .8f && trailer.getUpVectorDot() > .8f) {
            impulse *= .70f;
        }
    }
}
