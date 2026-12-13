package aces.w900;

import zombie.vehicles.BaseVehicle;

final class HighwayTrailer {
    private static final String STANDARD = "Base.AcesW900AircraftTrailer";
    private static final String EXTENDED = "Base.AcesW900AircraftTrailerExtended";

    private HighwayTrailer() {}

    static boolean matches(BaseVehicle vehicle) {
        return vehicle != null && (STANDARD.equals(vehicle.getScriptName()) || extended(vehicle));
    }

    static boolean extended(BaseVehicle vehicle) {
        return EXTENDED.equals(vehicle.getScriptName());
    }
}
