import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.DataInputStream;
import java.io.DataOutputStream;
import java.lang.reflect.InvocationTargetException;
import java.nio.file.Files;
import java.nio.file.Path;
import aces.w900.AircraftRoadCargo;
import aces.w900.AircraftCargoProfile;
import aces.w900.RoadsideConvoy;
import zombie.iso.IsoWorld;
import zombie.scripting.objects.ScriptModule;
import zombie.scripting.objects.VehicleScript;
import zombie.vehicles.BaseVehicle;

/** Round-trips Highway's actual cargo payload with the installed vehicle and item serializers. */
public final class NativeHighwayIgnitionCheck {
    public static void main(String[] args) throws Exception {
        NativeAircraftCargoCheck.setup(Path.of(args[0]), Path.of(args[1]), Path.of(args[2]));
        var snapshot = AircraftRoadCargo.class.getDeclaredMethod("snapshot", BaseVehicle.class);
        var restore = AircraftRoadCargo.class.getDeclaredMethod("restore", zombie.iso.IsoCell.class,
            byte[].class, int.class, String.class);
        var migrate = RoadsideConvoy.class.getDeclaredMethod("moveOriginalCardToIgnition", BaseVehicle.class);
        snapshot.setAccessible(true);
        restore.setAccessible(true);
        migrate.setAccessible(true);

        var aircraft = new BaseVehicle(null);
        aircraft.setScript("Base.VSCF16Block40");
        aircraft.setKeyId(731231);
        var card = NativeAircraftCargoCheck.item("VSCAircraftAccessCard");
        card.setKeyId(aircraft.getKeyId());
        int cardId = card.getID();
        // A convoy already saved by 0.0.13 carries its original card in this hold.
        aircraft.getPartById("VSCF16SurvivalHold").getItemContainer().AddItem(card);
        var payload = Path.of(args[3]);
        for (int trip = 0; trip < 3; trip++) {
            Files.write(payload, (byte[]) snapshot.invoke(null, aircraft));
            aircraft = (BaseVehicle) restore.invoke(null, null, Files.readAllBytes(payload),
                IsoWorld.getWorldVersion(), "Base.VSCF16Block40");
            if (trip == 0) migrate.invoke(null, aircraft);
            var current = aircraft.getCurrentKey();
            if (!aircraft.isKeysInIgnition() || current == null || current.getID() != cardId
                || current.getKeyId() != aircraft.getKeyId()
                || !"Base.VSCAircraftAccessCard".equals(current.getFullType())
                || aircraft.ignitionSwitch.getItems().size() != 1
                || !aircraft.getPartById("VSCF16SurvivalHold").getItemContainer().isEmpty())
                throw new AssertionError("Access card lost, copied, or changed on trip " + trip);
        }
        aircraft.ignitionSwitch.DoRemoveItem(aircraft.getCurrentKey());
        aircraft = (BaseVehicle) restore.invoke(null, null, snapshot.invoke(null, aircraft),
            IsoWorld.getWorldVersion(), "Base.VSCF16Block40");
        if (aircraft.isKeysInIgnition()) throw new AssertionError("Removed card regenerated");
        System.out.println("PASS original ignition card through three Highway cargo round trips and intentional removal");

        var scripts = ((ScriptModule) NativeVehicleSupport.module).vehicles.getScriptMap();
        scripts.remove("VSCF16Block40");
        for (String name : new String[]{"Cessna172", "PA18SuperCub", "MidwestHornet", "MiG29", "UH1BHuey", "MH92Nightfang", "VSCRafaleB"}) {
            var fixture = (VehicleScript) NativeVehicleSupport.load(
                "module Base { vehicle " + name + " { mass = 1000, } }", name);
            scripts.put(name, fixture);
            var vehicle = new BaseVehicle(null);
            String script = "Base." + name;
            vehicle.setScript(script);
            vehicle.setKeyId(777);
            if (!AircraftCargoProfile.isTransportAircraft(vehicle))
                throw new AssertionError("Unrecognized aircraft " + script);
            byte[] saved = (byte[]) snapshot.invoke(null, vehicle);
            scripts.remove(name);
            try {
                restore.invoke(null, null, saved, IsoWorld.getWorldVersion(), script);
                throw new AssertionError("Missing mod substituted a stock vehicle");
            } catch (InvocationTargetException e) {
                if (!("missing cargo script " + script).equals(e.getCause().getMessage())) throw e;
            }
            scripts.put(name, fixture);
            var restored = (BaseVehicle) restore.invoke(null, null, saved, IsoWorld.getWorldVersion(), script);
            if (!script.equals(restored.getScriptName()) || restored.getKeyId() != 777)
                throw new AssertionError("Aircraft identity was not preserved " + script);
        }
        checkHeader(0x56524331, 0, "Base.VSCF16Block40", 1.78f);
        checkHeader(0x56524331, 1, "Base.TrailerVSCAmmo", .55f);
        checkHeader(0x56524332, 0, "Base.Cessna172", .43f);
        checkHeader(0x56524332, 0, "Base.MH92Nightfang", .81f);
        System.out.println("PASS seven aircraft round trips, missing-mod safety and old/new cargo headers");
    }

    private static void checkHeader(int magic, int slot, String script, float height) throws Exception {
        var buffer = new ByteArrayOutputStream();
        try (var out = new DataOutputStream(buffer)) {
            out.writeInt(magic);
            out.writeUTF("LOADED");
            if (magic == 0x56524332) {
                out.writeUTF(script);
                out.writeFloat(height);
            }
        }
        var reader = AircraftRoadCargo.class.getDeclaredMethod("readHeader", DataInputStream.class, int.class);
        reader.setAccessible(true);
        try (var in = new DataInputStream(new ByteArrayInputStream(buffer.toByteArray()))) {
            var header = reader.invoke(null, in, slot);
            var cargoGetter = header.getClass().getDeclaredMethod("cargo");
            cargoGetter.setAccessible(true);
            var cargo = cargoGetter.invoke(header);
            var scriptGetter = cargo.getClass().getDeclaredMethod("script");
            var heightGetter = cargo.getClass().getDeclaredMethod("parkedHeight");
            scriptGetter.setAccessible(true);
            heightGetter.setAccessible(true);
            if (!script.equals(scriptGetter.invoke(cargo)) || (float)heightGetter.invoke(cargo) != height || in.available() != 0)
                throw new AssertionError("Incorrect cargo header for " + script);
        }
    }
}
