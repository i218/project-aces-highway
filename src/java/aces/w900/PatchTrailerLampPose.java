package aces.w900;

import me.zed_0xff.zombie_buddy.Patch;
import zombie.core.skinnedmodel.model.ModelSlotRenderData;
import zombie.vehicles.BaseVehicle;

@Patch(className = "zombie.core.skinnedmodel.model.ModelSlotRenderData", methodName = "init", strictMatch = true)
public final class PatchTrailerLampPose {
    @Patch.OnExit
    public static void exit(@Patch.This ModelSlotRenderData slot) {
        align(slot);
    }

    public static void align(ModelSlotRenderData slot) {
        if (slot.modelData.isEmpty()) return;
        var root = slot.modelData.getFirst();
        if (root.modelInstance == null || !(root.modelInstance.object instanceof BaseVehicle vehicle)
            || !AircraftRoadCargo.supports(vehicle, 0) || root.xfrm == null || !root.xfrm.isFinite()) return;
        // The lenses already contain their offsets from the deck in the mesh.
        for (var part : slot.modelData) {
            if (part != root && part.xfrm != null && part.model != null
                && (PatchViewpointDeckClear.usesTexture(part.tex, "AcesW900Lamps")
                    || PatchViewpointDeckClear.usesTexture(part.model.tex, "AcesW900Lamps"))) {
                part.xfrm.set(root.xfrm);
            }
        }
    }
}
