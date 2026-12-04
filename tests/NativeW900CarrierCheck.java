import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Set;
import java.util.stream.Collectors;
import java.util.Arrays;
import me.zed_0xff.zombie_buddy.Exposer;
import se.krka.kahlua.integration.annotations.LuaMethod;
import zombie.scripting.objects.VehicleScript;
import zombie.scripting.ScriptBucketCollection;
import zombie.scripting.ScriptManager;
import zombie.scripting.ScriptParser;
import zombie.scripting.objects.Item;
import zombie.scripting.objects.ItemType;
import zombie.scripting.objects.ScriptModule;
import zombie.scripting.objects.VehicleTemplate;
import zombie.vehicles.VehicleParts;
import zombie.inventory.ItemContainer;
import zombie.iso.IsoCell;
import zombie.iso.IsoGridSquare;
import zombie.iso.IsoWorld;
import zombie.vehicles.BaseVehicle;
import zombie.vehicles.VehicleDoor;
import zombie.vehicles.VehiclePart;
import aces.w900.AircraftRoadCargo;
import aces.w900.RoadsideConvoy;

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
                    || (capacity == 75 && !"AcesW900.initRightToolbox".equals(toolbox.luaFunctions.get("init")))
                    || !"Vehicles.Use.TrunkDoor".equals(toolbox.luaFunctions.get("use")))
                    throw new AssertionError("Invalid toolbox on the " + side + " of " + trailer.getName());
            }
        }
        var extendedHook = extended.getAttachmentById("trailerTruck");
        var packedCargo = extended.getPartById("AcesW900Cargo").getModelById("covered");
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
        Class<?> module = Class.forName("aces.w900.AircraftRoadCargo");
        var methods = Arrays.stream(module.getMethods()).map(m -> m.getAnnotation(LuaMethod.class))
            .filter(a -> a != null && a.global()).map(LuaMethod::name).collect(Collectors.toSet());
        if (!Exposer.isClassExposed(module) || !methods.equals(Set.of(
            "AcesW900CargoStatus", "AcesW900CargoView", "AcesW900CargoLoad", "AcesW900CargoUnload",
            "AcesW900CargoTick", "AcesW900EnsureTrailerKey")))
            throw new AssertionError("Unexpected Zombie Buddy registration");
        zombie.core.random.RandStandard.INSTANCE.init();
        zombie.ZomboidFileSystem.instance.base.set(Path.of(args[0]).toFile());
        checkKeys(carrier);
        checkSlots(carrier, extended);
        checkConvoy(extended, f16);
        if (args.length > 3) checkPetyarbuilt(Path.of(args[3]), pin, extendedHook);
        System.out.println("PASS stock vehicle parser, standalone Highway wheels, fifth-wheel attachment and Java registration");
    }

    private static void checkConvoy(VehicleScript extended, VehicleScript f16) throws Exception {
        var module = RoadsideConvoy.class;
        var method = module.getMethod("spawn").getAnnotation(LuaMethod.class);
        if (!Exposer.isClassExposed(module) || !method.global() ||
            !"AcesW900SpawnDixieConvoy".equals(method.name()))
            throw new AssertionError("Dixie placement is not exposed to Lua");
        if (f16.getPartById("VSCF16SurvivalHold").container == null)
            throw new AssertionError("F-16 access card needs an accessible storage part");
        var align = module.getDeclaredMethod("alignHitches", BaseVehicle.class, BaseVehicle.class);
        align.setAccessible(true);
        for (float hitch : new float[]{-1.9649f, -3.3385f}) {
            var script = (VehicleScript)NativeVehicleSupport.load(
                "module Base { vehicle ConvoyTractor { attachment trailerTruck { offset = 0 0 " + hitch + ", } } }",
                "ConvoyTractor");
            var tractor = trailer(script);
            var deck = trailer(extended);
            tractor.setX(10588.5f);
            tractor.setY(11113.5f);
            tractor.savedRot.rotationY(zombie.iso.IsoDirections.S.toAngle() + (float)Math.PI);
            align.invoke(null, tractor, deck);
            if (Math.abs(deck.getX() - tractor.getX()) > .002 || deck.getY() >= tractor.getY()
                || deck.getY() - extended.getExtents().z / 2 < 11092
                || tractor.getY() - deck.getY() < 9)
                throw new AssertionError("Trailer must sit behind the southbound tractor within the reserved area");
        }
        System.out.println("PASS Dixie Java registration, access-card storage and both southbound rig lengths");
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

    private static void checkSlots(VehicleScript carrier, VehicleScript extended) throws Exception {
        var compact = trailer(carrier);
        var longDeck = trailer(extended);
        compact.sqlId = longDeck.sqlId = 2301;
        var supports = AircraftRoadCargo.class.getDeclaredMethod("supports", BaseVehicle.class, int.class);
        var manifest = AircraftRoadCargo.class.getDeclaredMethod("manifest", BaseVehicle.class, int.class);
        supports.setAccessible(true);
        manifest.setAccessible(true);
        for (int slot = 0; slot < 3; slot++) {
            if (!Boolean.TRUE.equals(supports.invoke(null, longDeck, slot))
                || ((Boolean)supports.invoke(null, compact, slot)) != (slot == 0))
                throw new AssertionError("Unexpected cargo eligibility for slot " + slot);
            var file = ((Path)manifest.invoke(null, longDeck, slot)).getFileName().toString();
            String expected = slot == 0 ? "2301.bin" : "2301-cart-" + slot + ".bin";
            if (!expected.equals(file)) throw new AssertionError("Cargo file overlap at " + slot);
            if (slot > 0 && !"unavailable".equals(AircraftRoadCargo.load(null, longDeck, null, slot)))
                throw new AssertionError("A retired cart slot still accepts new cargo");
        }
        System.out.println("PASS both trailer scripts and independent persistent cargo slots");
    }

    private static void checkKeys(VehicleScript carrier) throws Exception {
        var module = (ScriptModule) NativeVehicleSupport.module;
        var items = ScriptManager.class.getDeclaredField("items");
        items.setAccessible(true);
        ((ScriptBucketCollection<?>) items.get(ScriptManager.instance)).registerModule(module);
        var carKey = new Item();
        carKey.setModule(module);
        carKey.setName("CarKey");
        carKey.setItemType(ItemType.KEY);
        module.items.getScriptMap().put("CarKey", carKey);

        IsoWorld.instance.currentCell = new IsoCell(1, 1);
        var nativeKey = trailer(carrier);
        nativeKey.addedToWorld = true;
        nativeKey.keySpawned = 1;
        var nativeBox = nativeKey.getPartById("AcesW900ToolboxL");
        if (!AircraftRoadCargo.ensureTrailerKey(nativeKey) || !nativeBox.getItemContainer().isEmpty()
            || !nativeBox.getDoor().isLocked()) throw new AssertionError("Native key was replaced");

        var fallback = trailer(carrier);
        var box = fallback.getPartById("AcesW900ToolboxL");
        if (AircraftRoadCargo.ensureTrailerKey(fallback) || !box.getItemContainer().isEmpty())
            throw new AssertionError("Fallback preempted the native roll");
        fallback.addedToWorld = true;
        if (!AircraftRoadCargo.ensureTrailerKey(fallback) || box.getDoor().isLocked()
            || !fallback.getKeySpawned() || box.getItemContainer().haveThisKeyId(fallback.getKeyId()) == null)
            throw new AssertionError("Missing matching key in the unlocked toolbox");
        box.getItemContainer().removeAllItems();
        if (!AircraftRoadCargo.ensureTrailerKey(fallback) || !box.getItemContainer().isEmpty())
            throw new AssertionError("Taking the key regenerated a copy");
        System.out.println("PASS native key precedence, matching toolbox key and one-time provision");
    }

    private static BaseVehicle trailer(VehicleScript carrier) throws Exception {
        var trailer = new BaseVehicle(IsoWorld.instance.currentCell);
        var script = BaseVehicle.class.getDeclaredField("script");
        script.setAccessible(true);
        script.set(trailer, carrier);
        var name = BaseVehicle.class.getDeclaredField("scriptName");
        name.setAccessible(true);
        name.set(trailer, "Base." + carrier.getName());
        trailer.setKeyId(4191);
        trailer.setCurrent(new IsoGridSquare(null, null, 20, 20, 0));
        var box = new VehiclePart(trailer);
        var id = VehiclePart.class.getDeclaredField("partId");
        id.setAccessible(true);
        id.set(box, "AcesW900ToolboxL");
        var door = VehiclePart.class.getDeclaredField("door");
        door.setAccessible(true);
        door.set(box, new VehicleDoor(box));
        box.getDoor().setLocked(true);
        box.setItemContainer(new ItemContainer());
        var parts = BaseVehicle.class.getDeclaredField("parts");
        parts.setAccessible(true);
        ((VehicleParts) parts.get(trailer)).add(box);
        return trailer;
    }
}
