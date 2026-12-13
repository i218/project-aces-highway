package aces.w900;

import java.util.Locale;
import zombie.characters.IsoGameCharacter;
import zombie.characters.IsoPlayer;
import zombie.core.Core;
import zombie.debug.DebugLog;
import zombie.vehicles.BaseVehicle;

/** Read-only height samples for comparing a tractor alone and with a Highway trailer. */
public final class HighwayTurnTrace {
    private static final long SAMPLE_NANOS = 100_000_000L;
    private static final long TURN_TAIL_NANOS = 650_000_000L;
    private static final long STALE_NANOS = 2_000_000_000L;
    private static final float LEVEL_HEIGHT = 2.4494896f;

    private HighwayTurnTrace() {}

    public static boolean enabled() {
        return Core.debug;
    }

    public static double viewpointHeight(double originY, float eyeY) {
        // Viewpoint stores the scene origin in render units. Its Y axis is vertical.
        return (originY + eyeY) / LEVEL_HEIGHT;
    }

    public static final class Track {
        private int playerIndex;
        private short tractorId;
        private short trailerId;
        private boolean attached;
        private long lastSeen;
        private long lastLog;
        private long lastTurn;
        private double previousCameraZ;
        private float previousPlayerZ;
        private int previousSquareZ;
        private int previousTruckSquareZ;

        public synchronized void sample(String source, long frame, IsoGameCharacter character, double cameraZ) {
            if (!(character instanceof IsoPlayer local) || !local.isLocalPlayer()) return;
            BaseVehicle tow = character.getVehicle();
            if (tow == null) return;
            BaseVehicle hitched = tow.getVehicleTowing();
            String towName = tow.getScriptName();
            String trailerName = hitched == null ? "none" : hitched.getScriptName();
            if (towName == null || (!towName.startsWith("Base.MXMS_WS4900") && !isHighway(trailerName))) return;

            long now = System.nanoTime();
            short nextTrailer = hitched == null ? 0 : hitched.getId();
            int nextPlayer = local.getIndex();
            boolean newRig = lastSeen == 0 || nextPlayer != playerIndex || tow.getId() != tractorId
                || (hitched != null) != attached || nextTrailer != trailerId || now - lastSeen > STALE_NANOS;
            playerIndex = nextPlayer;
            tractorId = tow.getId();
            trailerId = nextTrailer;
            attached = hitched != null;
            lastSeen = now;
            if (newRig) lastTurn = now - TURN_TAIL_NANOS;

            float speed = tow.getCurrentSpeedKmHour();
            float steer = tow.getCurrentSteering();
            boolean moving = Math.abs(speed) >= .5f;
            if (moving && Math.abs(steer) >= .015f) lastTurn = now;

            float playerZ = character.getZ();
            var square = character.getCurrentSquare();
            var truckSquare = tow.getCurrentSquare();
            int squareZ = square == null ? Integer.MIN_VALUE : square.getZ();
            int truckSquareZ = truckSquare == null ? Integer.MIN_VALUE : truckSquare.getZ();
            boolean heightStep = !newRig && (squareZ != previousSquareZ
                || truckSquareZ != previousTruckSquareZ || Math.abs(playerZ - previousPlayerZ) >= .10f
                || Double.isFinite(cameraZ) != Double.isFinite(previousCameraZ)
                || Math.abs(cameraZ - previousCameraZ) >= .18);
            previousCameraZ = cameraZ;
            previousPlayerZ = playerZ;
            previousSquareZ = squareZ;
            previousTruckSquareZ = truckSquareZ;

            boolean inTurn = now - lastTurn < TURN_TAIL_NANOS;
            if (!newRig && !(heightStep && (inTurn || moving)) && !(inTurn && now - lastLog >= SAMPLE_NANOS)) return;
            lastLog = now;
            DebugLog.log(String.format(Locale.ROOT,
                "[Aces Highway Turn] source=%s frame=%d event=%s tractor=%s#%d trailer=%s speed=%.1f steer=%+.3f "
                + "cameraZ=%.3f playerZ=%.3f squareZ=%s truckZ=%.3f truckSquareZ=%s x=%.2f y=%.2f",
                source, frame, newRig ? "rig" : heightStep ? "height" : "turn",
                towName, tow.getId(), hitched == null ? "none" : trailerName + "#" + hitched.getId(), speed, steer,
                cameraZ, playerZ, level(squareZ), tow.getZ(), level(truckSquareZ), character.getX(), character.getY()));
        }
    }

    private static boolean isHighway(String script) {
        return "Base.AcesW900AircraftTrailer".equals(script) || "Base.AcesW900AircraftTrailerExtended".equals(script);
    }

    private static String level(int value) {
        return value == Integer.MIN_VALUE ? "none" : Integer.toString(value);
    }
}
