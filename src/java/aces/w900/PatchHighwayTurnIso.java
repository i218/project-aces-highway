package aces.w900;

import me.zed_0xff.zombie_buddy.Patch;
import zombie.iso.IsoCamera;

@Patch(className = "zombie.iso.IsoCamera$FrameState", methodName = "set", strictMatch = true)
public final class PatchHighwayTurnIso {
    private static final HighwayTurnTrace.Track TRACK = new HighwayTurnTrace.Track();

    @Patch.OnExit
    public static void exit(@Patch.This IsoCamera.FrameState frame) {
        capture(frame);
    }

    public static void capture(IsoCamera.FrameState frame) {
        if (HighwayTurnTrace.enabled() && !frame.paused) {
            TRACK.sample("iso-frame", frame.frameCount, frame.camCharacter, frame.camCharacterZ);
        }
    }
}
