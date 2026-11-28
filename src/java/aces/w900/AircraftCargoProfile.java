package aces.w900;

import java.util.Map;
import me.zed_0xff.zombie_buddy.Exposer.LuaClass;
import se.krka.kahlua.integration.annotations.LuaMethod;
import se.krka.kahlua.vm.KahluaTable;
import zombie.vehicles.BaseVehicle;

@LuaClass(name="AcesW900.AircraftCargoProfile")
public final class AircraftCargoProfile {
    static final String F16 = "Base.VSCF16Block40";
    static final String RAFALE = "Base.VSCRafaleB";
    static final String HUEY = "Base.UH1BHuey";
    static final String NIGHTFANG = "Base.MH92Nightfang";
    static final String COBRA = "Base.AH1SuperCobra";
    private static final Footprint LIGHT = new Footprint(6.4, 5.0);
    private static final Footprint ROTORCRAFT = new Footprint(8.5, 10.0);
    private static final Map<String, Footprint> AIRCRAFT = Map.of(
        F16, new Footprint(5.6, 9),
        RAFALE, new Footprint(6.0, 8.5),
        "Base.Cessna172", LIGHT,
        "Base.PA18SuperCub", LIGHT,
        "Base.MidwestHornet", LIGHT,
        "Base.MiG29", new Footprint(7.4, 10.2),
        HUEY, ROTORCRAFT,
        NIGHTFANG, ROTORCRAFT,
        COBRA, ROTORCRAFT
    );
    private static final String[] LEGACY_FLIGHT_STATES = {
        "C172FlightData", "PA18FlightData", "MWHFlightData", "JetFlightData"
    };
    static final Footprint CART = new Footprint(1.55, 2.7);

    record Footprint(double halfWidth, double halfLength) {}

    private AircraftCargoProfile() {}

    static Footprint find(String script) {
        return script == null ? null : AIRCRAFT.get(script);
    }

    @LuaMethod(name="AcesW900IsTransportAircraft", global=true)
    public static boolean isTransportAircraft(BaseVehicle vehicle) {
        return vehicle != null && find(vehicle.getScriptName()) != null;
    }

    static boolean parked(BaseVehicle vehicle) {
        var data = vehicle.getModData();
        if (data.rawget("AviationCoreAirbornePersistenceV1") instanceof KahluaTable state
            && Boolean.TRUE.equals(state.rawget("airborne"))) return false;
        for (String key : LEGACY_FLIGHT_STATES) {
            if (data.rawget(key) instanceof KahluaTable state && state.rawget("mode") instanceof String mode
                && !"GROUND".equals(mode)) return false;
        }
        return true;
    }
}
