import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Set;
import me.zed_0xff.zombie_buddy.Exposer;
import se.krka.kahlua.integration.annotations.LuaMethod;
import zombie.scripting.objects.VehicleScript;
import zombie.scripting.ScriptParser;
import zombie.scripting.objects.ScriptModule;
import zombie.scripting.objects.VehicleTemplate;

final class NativeW900CarrierCheck {
    public static void main(String[] args) throws Exception {
        NativeVehicleSupport.stockTemplates(Path.of(args[0]));
        String source = Files.readString(Path.of(args[1]));
        var base = (ScriptModule) NativeVehicleSupport.module;
        var blocks = ScriptParser.parse(ScriptParser.stripComments(source).replace("template vehicle ", "vehicle "));
        var template = blocks.getBlock("module", "Base").getBlock("vehicle", "AcesW900TrailerBase");
        base.vehicleTemplates.getScriptMap().put(template.id,
            new VehicleTemplate(base, template.id, NativeVehicleSupport.blockText(template)));
        VehicleScript carrier = (VehicleScript) NativeVehicleSupport.load(
            source, "AcesW900AircraftTrailer");
        VehicleScript extended = (VehicleScript) NativeVehicleSupport.load(
            source, "AcesW900AircraftTrailerExtended");
        VehicleScript f16 = (VehicleScript) NativeVehicleSupport.load(
            Files.readString(Path.of(args[2])), "VSCF16Block40");
        var pin = carrier.getAttachmentById("trailerTruck");
        if (pin == null || !pin.getCanAttach().contains("trailerTruck") || pin.getOffset().z <= 6.79f)
            throw new AssertionError("Missing W900-compatible fifth wheel");
        if (f16.getAttachmentById("trailerTruck") != null || carrier.getPartById("ATAMultiSlotWrecker") != null)
            throw new AssertionError("Stock towing or road-vehicle loader leaked into the aircraft route");
        if (carrier.getWheelCount() != 4 || carrier.getPassengerCount() != 0
            || carrier.getExtents().x < 3.4f || carrier.getExtents().z < 14f)
            throw new AssertionError("Unexpected carrier dimensions or wheel setup");
        var wheelModel = blocks.getBlock("module", "Base").getBlock("model", "AcesHighwayDualWheel");
        var media = Path.of(args[1]).toAbsolutePath().getParent().getParent();
        if (wheelModel == null || !Files.isRegularFile(media.resolve("models_X/AcesHighwayDualWheel.x"))
            || !Files.isRegularFile(media.resolve("textures/Vehicles/AcesHighwayDualWheel.png")))
            throw new AssertionError("Missing packaged Highway wheel assets");
        for (var trailer : Set.of(carrier, extended)) {
            for (String wheel : Set.of("FrontLeft", "FrontRight", "RearLeft", "RearRight")) {
                var part = trailer.getPartById("Tire" + wheel);
                var model = part.getModelById("InflatedTirePlusWheel");
                if (part.getModelCount() != 1 || !wheel.equals(part.wheel)
                    || !"Vehicles.Init.Tire".equals(part.luaFunctions.get("init"))
                    || model == null || !"Base.AcesHighwayDualWheel".equals(model.getFile())
                    || model.getScale() != 1.08f)
                    throw new AssertionError("Missing Highway wheel on " + trailer.getName() + ": " + wheel);
            }
        }
        if (carrier.neverSpawnKey()) throw new AssertionError("Native key roll must stay enabled");
        for (var trailer : Set.of(carrier, extended)) {
            for (String side : Set.of("Left", "Right")) {
                var toolbox = trailer.getPartById("AcesW900Toolbox" + side.charAt(0));
                int capacity = side.equals("Right") ? 75 : 25;
                if (toolbox == null || toolbox.door == null || toolbox.container == null
                    || toolbox.container.capacity != capacity || !"AcesW900.toolboxAccess".equals(toolbox.container.luaTest)
                    || !"AcesW900.initToolbox".equals(toolbox.luaFunctions.get("init"))
                    || !"Vehicles.Use.TrunkDoor".equals(toolbox.luaFunctions.get("use")))
                    throw new AssertionError("Invalid toolbox on the " + side + " of " + trailer.getName());
            }
        }
        var extendedHook = extended.getAttachmentById("trailerTruck");
        var packedCargo = extended.getPartById("AcesW900Cargo").getModelById("packed");
        if (extendedHook == null || extendedHook.getOffset().z < 8
            || extended.getWheelCount() != 4 || extended.getExtents().x < 4.2f
            || extended.getExtents().z > 18
            || !"AcesW900AircraftDeck".equals(carrier.getModel().getFile())
            || !"AcesW900ExtendedDeck".equals(extended.getModel().getFile())
            || carrier.getPhysicsShapeCount() != 4 || extended.getPhysicsShapeCount() != 4
            || Math.abs(extended.getWheel(0).offset.z + 3.74f) > 0.001f || extended.neverSpawnKey()
            || extended.getPartById("AcesW900ToolboxL") == null
            || !"AcesW900PackedF16".equals(packedCargo.getFile())
            || extended.getPartById("AcesW900CartL") != null
            || extended.getPartById("AcesW900CartR") != null
            || carrier.getPartById("AcesW900CartL") != null)
            throw new AssertionError("Extended variant geometry, cargo or inherited parts are invalid");
        Exposer.exposeAnnotatedClasses("aces.w900");
        Class<?> visual = Class.forName("aces.w900.AircraftCargoVisual");
        if (!Exposer.isClassExposed(visual) || visual.getMethod("show", zombie.vehicles.BaseVehicle.class,
                String.class).getAnnotation(LuaMethod.class) == null)
            throw new AssertionError("Cargo visual was not exposed");
        try {
            Class.forName("aces.w900.AircraftRoadCargo");
            throw new AssertionError("Retired Java cargo loader was packaged");
        } catch (ClassNotFoundException expected) {
            // Active cargo and key provisioning are covered by the Lua fixtures.
        }
        for (var trailer : Set.of(carrier, extended)) {
            var ballast = trailer.getPartById("AcesW900CargoWeight");
            if (ballast == null || ballast.getModelCount() != 0)
                throw new AssertionError("Cargo ballast should be an inherited model-free part");
        }
        if (f16.getPartById("VSCF16SurvivalHold").container == null)
            throw new AssertionError("Legacy F-16 access cards need their original storage part");
        if (args.length > 3) checkPetyarbuilt(Path.of(args[3]), pin, extendedHook);
        System.out.println("PASS stock vehicle parser, standalone Highway wheels, fifth-wheel attachment and Java registration");
    }

    private static void checkPetyarbuilt(Path path, zombie.scripting.objects.ModelAttachment... trailerPins) throws Exception {
        var source = ScriptParser.parse(ScriptParser.stripComments(Files.readString(path))).getBlock("module", "Base");
        for (String name : Set.of("ATAPetyarbuilt", "ATAPetyarbuiltSleeper", "ATAPetyarbuiltSleeperLong")) {
            var hitch = source.getBlock("vehicle", name).getBlock("attachment", "trailerTruck");
            var fixture = "module Base { vehicle " + name + " {" + NativeVehicleSupport.blockText(hitch) + "} }";
            var tractor = (VehicleScript)NativeVehicleSupport.load(fixture, name);
            var tractorPin = tractor.getAttachmentById("trailerTruck");
            if (tractorPin == null || tractorPin.getOffset().z > -3)
                throw new AssertionError("Missing installed fifth wheel for " + name);
            for (var trailerPin : trailerPins) {
                if (!trailerPin.getCanAttach().contains(tractorPin.getId())
                    || tractorPin.getCanAttach() != null && !tractorPin.getCanAttach().contains(trailerPin.getId()))
                    throw new AssertionError("Incompatible native hitch list for " + name);
            }
        }
        System.out.println("PASS installed Petyarbuilt fifth-wheel IDs and both carrier allowlists");
    }

}
