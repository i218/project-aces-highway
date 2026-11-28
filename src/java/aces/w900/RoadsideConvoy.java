package aces.w900;

import java.io.IOException;
import java.util.ArrayList;
import java.util.Locale;
import org.joml.Vector3f;
import me.zed_0xff.zombie_buddy.Exposer.LuaClass;
import se.krka.kahlua.integration.annotations.LuaMethod;
import zombie.SandboxOptions;
import zombie.VirtualZombieManager;
import zombie.core.random.Rand;
import zombie.inventory.InventoryItem;
import zombie.inventory.InventoryItemFactory;
import zombie.iso.IsoChunk;
import zombie.iso.IsoDirections;
import zombie.iso.IsoGridSquare;
import zombie.iso.IsoWorld;
import zombie.iso.objects.IsoDeadBody;
import zombie.network.GameClient;
import zombie.network.GameServer;
import zombie.scripting.ScriptManager;
import zombie.scripting.objects.VehicleScript;
import zombie.vehicles.BaseVehicle;
import zombie.vehicles.VehiclesDB2;

@LuaClass(name="AcesW900.RoadsideConvoy")
public final class RoadsideConvoy {
    private static final String SCENE = "AcesW900DixieConvoy";
    static final String ACCESS_CARD = "Base.VSCAircraftAccessCard";
    private static final String HITCH = "trailerTruck";
    private static final String AIRCRAFT = AircraftCargoProfile.F16;
    private static final String TRAILER = "Base.AcesW900AircraftTrailerExtended";
    private static final float X = 10588.5f;
    private static final float Y = 11113.5f;
    private static final int BODY_X = 10585;
    private static final int BODY_Y = 11110;
    private static final IsoDirections FACING = IsoDirections.S;

    private record Tractor(String script, String skin, boolean pristine, boolean w900) {}
    private static final Tractor[] TRACTORS = {
        new Tractor("Base.SemiTruck", "/vehicles_rsemitruck_black", true, true),
        new Tractor("Base.SemiTruck_mil", "/vehicles_rsemitruck_green_camo", false, true),
        new Tractor("Base.SemiTruck", "/vehicles_rsemitruck_black", false, true),
        new Tractor("Base.ATAPetyarbuiltSleeper", "/ata_petyarbuilt_base_black", false, false)
    };

    private record Choice(Tractor tractor, int skin) {}

    private RoadsideConvoy() {}

    @LuaMethod(name="AcesW900SpawnDixieConvoy", global=true)
    public static String spawn() {
        if (GameClient.client || IsoWorld.instance == null || IsoWorld.instance.currentCell == null)
            return "wait";
        var options = SandboxOptions.getInstance();
        if (!options.trafficJam.getValue() || !options.enableVehicles.getValue()
            || ScriptManager.instance.getVehicle(AIRCRAFT) == null) return "disabled";
        // Check the vanilla southbound wreck zone, in addition to the Lua map provenance check.
        var zone = IsoWorld.instance.getMetaGrid().getVehicleZoneAt(10588, 11121, 0);
        if (zone == null || !"trafficjams".equalsIgnoreCase(zone.getName())
            || zone.getX() != 10585 || zone.getY() != 11120
            || zone.getWidth() != 6 || zone.getHeight() != 83) return "disabled";

        for (BaseVehicle vehicle : IsoWorld.instance.currentCell.getVehicles()) {
            if (isSceneVehicle(vehicle)) return "placed";
        }
        // Both tractor lengths fit here. Check before calling any part creation code.
        for (int x = 10586; x <= 10590; x++) {
            for (int y = 11092; y <= 11119; y++) {
                if (!clear(AircraftRoadCargo.square(x, y, 0))) return "wait";
            }
        }
        var first = AircraftRoadCargo.square(BODY_X, BODY_Y, 0);
        var second = AircraftRoadCargo.square(BODY_X, BODY_Y + 2, 0);
        if (!clear(first) || !clear(second)) return "wait";

        BaseVehicle tractor = null, trailer = null;
        IsoDeadBody firstBody = null, secondBody = null;
        boolean cargoStored = false;
        try {
            Choice choice = chooseTractor();
            tractor = create(choice.tractor.script, choice.skin, X, Y);
            trailer = create(TRAILER, -1, X, Y);
            alignHitches(tractor, trailer);
            if (!reservePair(tractor, trailer)) return "wait";
            var aircraft = create(AIRCRAFT, -1, trailer.getX(), trailer.getY());
            aircraft.setSquare(AircraftRoadCargo.square((int)aircraft.getX(), (int)aircraft.getY(), 0));
            prepareAircraft(aircraft);
            tractor.keySpawned = 1;
            var truckKey = tractor.createVehicleKey();
            if (truckKey == null) throw new IOException("missing tractor key");
            place(tractor);
            trailer.setPreviouslyEntered(true);
            place(trailer);
            configure(tractor, choice.tractor.pristine);
            configure(trailer, choice.tractor.pristine);
            if (choice.tractor.w900) installBullbar(tractor, choice.tractor.pristine);
            if (!AircraftRoadCargo.ensureTrailerKey(trailer)) throw new IOException("missing trailer key");
            tractor.addPointConstraint(null, trailer, HITCH, HITCH, Boolean.FALSE);
            if (tractor.getVehicleTowing() != trailer || trailer.getVehicleTowedBy() != tractor)
                throw new IOException("could not couple semitrailer");
            AircraftRoadCargo.storeSceneAircraft(trailer, aircraft);
            cargoStored = true;
            boolean keyOnFirst = Rand.Next(2) == 0;
            firstBody = soldier(first, keyOnFirst ? truckKey : null);
            secondBody = soldier(second, keyOnFirst ? null : truckKey);
            trailer.getModData().rawset(SCENE, true);
            tractor.getModData().rawset(SCENE, true);
            VehiclesDB2.instance.updateVehicle(trailer);
            VehiclesDB2.instance.updateVehicle(tractor);
            if (GameServer.server) {
                GameServer.sendCorpse(firstBody);
                GameServer.sendCorpse(secondBody);
            }
            return "placed";
        } catch (Exception ex) {
            if (firstBody != null) first.removeCorpse(firstBody, false);
            if (secondBody != null) second.removeCorpse(secondBody, false);
            if (cargoStored) {
                try {
                    AircraftRoadCargo.discardSceneAircraft(trailer);
                } catch (IOException cleanup) {
                    ex.addSuppressed(cleanup);
                }
            }
            remove(tractor);
            remove(trailer);
            System.err.println("[Aces Highway] Dixie convoy placement failed: " + ex);
            return "error";
        }
    }

    private static boolean clear(IsoGridSquare square) {
        return square != null && square.getChunk() != null && square.isOutside()
            && square.TreatAsSolidFloor() && !square.isWaterSquare() && square.isFree(false)
            && !square.isSolid() && !square.isSolidTrans() && !square.isVehicleIntersecting()
            && !square.hasNonHoppableWall(true) && !square.hasNonHoppableWall(false)
            && square.getMovingObjects().isEmpty();
    }

    private static Choice chooseTractor() throws IOException {
        var choices = new ArrayList<Choice>();
        for (Tractor tractor : TRACTORS) {
            VehicleScript script = ScriptManager.instance.getVehicle(tractor.script);
            if (script == null) continue;
            for (int i = 0; i < script.getSkinCount(); i++) {
                String texture = script.getSkin(i).texture;
                if (texture != null && texture.toLowerCase(Locale.ROOT).endsWith(tractor.skin)) {
                    choices.add(new Choice(tractor, i));
                    break;
                }
            }
        }
        if (choices.isEmpty()) throw new IOException("no supported tractor skins");
        return choices.get(Rand.Next(choices.size()));
    }

    private static BaseVehicle create(String script, int skin, float x, float y) throws IOException {
        if (ScriptManager.instance.getVehicle(script) == null)
            throw new IOException("missing vehicle script " + script);
        var vehicle = new BaseVehicle(IsoWorld.instance.currentCell);
        vehicle.setScript(script);
        if (skin >= 0) vehicle.setSkinIndex(skin);
        vehicle.setDir(FACING);
        vehicle.savedRot.rotationY(FACING.toAngle() + (float)Math.PI);
        vehicle.jniTransform.setRotation(vehicle.savedRot);
        vehicle.setX(x);
        vehicle.setY(y);
        vehicle.setZ(0);
        return vehicle;
    }

    static void alignHitches(BaseVehicle tractor, BaseVehicle trailer) throws IOException {
        var truckPin = tractor.getTowingLocalPos(HITCH, new Vector3f());
        var deckPin = trailer.getTowedByLocalPos(HITCH, new Vector3f());
        if (truckPin == null || deckPin == null) throw new IOException("missing fifth wheel");
        var offset = tractor.savedRot.transform(truckPin.sub(deckPin));
        trailer.setX(tractor.getX() + offset.x);
        trailer.setY(tractor.getY() + offset.z);
    }

    private static boolean reservePair(BaseVehicle tractor, BaseVehicle trailer) {
        if (!IsoChunk.doSpawnedVehiclesInInvalidPosition(tractor)) return false;
        // The kingpin sits over the tractor's rear axle. Check both against
        // unrelated vehicles without treating this fifth-wheel overlap as a collision.
        IsoChunk.removeFromCheckedVehicles(tractor);
        if (!IsoChunk.doSpawnedVehiclesInInvalidPosition(trailer)) return false;
        IsoChunk.addFromCheckedVehicles(tractor);
        return true;
    }

    private static void prepareAircraft(BaseVehicle aircraft) throws IOException {
        // The same create/init callbacks as native vehicle spawning, with no world vehicle to duplicate.
        aircraft.getParts().createParts();
        aircraft.getParts().initParts();
        aircraft.setGeneralPartCondition(1.3f, 10f);
        aircraft.setRust(0f);
        InventoryItem card = InventoryItemFactory.CreateItem(ACCESS_CARD);
        if (card == null) throw new IOException("missing F-16 access card");
        card.setKeyId(aircraft.getKeyId());
        aircraft.setCurrentKey(card);
        if (aircraft.getCurrentKey() != card) throw new IOException("could not insert F-16 access card");
        aircraft.keySpawned = 1;
        aircraft.setPreviouslyEntered(true);
    }

    static boolean isSceneVehicle(BaseVehicle vehicle) {
        return Boolean.TRUE.equals(vehicle.getModData().rawget(SCENE));
    }

    static void moveOriginalCardToIgnition(BaseVehicle aircraft) {
        if (aircraft.isKeysInIgnition()) return;
        var hold = aircraft.getPartById("VSCF16SurvivalHold");
        if (hold == null || hold.getItemContainer() == null) return;
        var container = hold.getItemContainer();
        for (int i = 0; i < container.getItems().size(); i++) {
            InventoryItem card = container.getItems().get(i);
            if (ACCESS_CARD.equals(card.getFullType()) && card.getKeyId() == aircraft.getKeyId()) {
                container.DoRemoveItem(card);
                aircraft.setCurrentKey(card);
                return;
            }
        }
    }

    private static void place(BaseVehicle vehicle) throws IOException {
        var square = AircraftRoadCargo.square((int)vehicle.getX(), (int)vehicle.getY(), 0);
        if (square == null) throw new IOException("placement square unloaded");
        vehicle.setSquare(square);
        vehicle.setCurrentSquare(square);
        vehicle.chunk = square.getChunk();
        vehicle.chunk.vehicles.add(vehicle);
        vehicle.addToWorld();
        VehiclesDB2.instance.addVehicle(vehicle);
        if (vehicle.getId() < 0 || vehicle.getSqlId() < 1 || vehicle.isRemovedFromWorld())
            throw new IOException("vehicle was not registered " + vehicle.getScriptName());
    }

    private static void configure(BaseVehicle vehicle, boolean pristine) {
        for (int i = 0; i < vehicle.getPartCount(); i++) {
            var part = vehicle.getPartByIndex(i);
            var item = part.getInventoryItem();
            if (item != null) {
                int condition = pristine ? 100 : Rand.Next(38, 74);
                part.setCondition(condition);
                item.setCondition(Math.max(1, Math.round(item.getConditionMax() * condition / 100f)));
                if (GameServer.server) vehicle.transmitPartCondition(part);
            }
            var door = part.getDoor();
            if (door != null && (part.getId().startsWith("Door") || part.getId().startsWith("AcesW900Toolbox"))) {
                door.setLocked(false);
                door.setOpen(true);
                if (GameServer.server) vehicle.transmitPartDoor(part);
            }
        }
        vehicle.setRust(pristine ? 0f : Rand.Next(.22f, .42f));
        vehicle.currentFrontEndDurability = pristine ? vehicle.frontEndDurability : vehicle.frontEndDurability * 2 / 3;
        vehicle.currentRearEndDurability = pristine ? vehicle.rearEndDurability : vehicle.rearEndDurability * 2 / 3;
        vehicle.updatePartStats();
        vehicle.updateDamageOverlayLater();
    }

    private static void installBullbar(BaseVehicle tractor, boolean pristine) throws IOException {
        var bullbar = tractor.getPartById("ArmorBullbar");
        if (bullbar == null) throw new IOException("missing W900 bullbar part");
        if (bullbar.getInventoryItem() == null) {
            InventoryItem item = InventoryItemFactory.CreateItem("Base.SemiTruckBullbar_Item2");
            if (item == null) throw new IOException("missing W900 bullbar item");
            bullbar.setInventoryItem(item);
        }
        var item = bullbar.getInventoryItem();
        int condition = pristine ? 100 : Rand.Next(38, 74);
        bullbar.setCondition(condition);
        item.setCondition(Math.max(1, Math.round(item.getConditionMax() * condition / 100f)));
        bullbar.setModelVisible("Default", true);
        if (GameServer.server) {
            tractor.transmitPartItem(bullbar);
            tractor.transmitPartCondition(bullbar);
        }
    }

    private static IsoDeadBody soldier(IsoGridSquare square, InventoryItem key) throws IOException {
        var manager = VirtualZombieManager.instance;
        manager.choices.clear();
        manager.choices.add(square);
        var soldier = manager.createRealZombieAlways(IsoDirections.getRandom(), false);
        if (soldier == null) throw new IOException("could not create roadside casualty");
        soldier.dressInPersistentOutfit("ArmyCamoGreen");
        soldier.dressInRandomOutfit = false;
        soldier.DoZombieInventory();
        var body = new IsoDeadBody(soldier, true);
        body.setFakeDead(false);
        if (key != null && body.getContainer().AddItem(key) == null) {
            square.removeCorpse(body, false);
            throw new IOException("could not stow tractor key");
        }
        return body;
    }

    private static void remove(BaseVehicle vehicle) {
        if (vehicle == null) return;
        IsoChunk.removeFromCheckedVehicles(vehicle);
        if (vehicle.addedToWorld) vehicle.permanentlyRemove();
        else if (vehicle.chunk != null) vehicle.chunk.vehicles.remove(vehicle);
    }
}
