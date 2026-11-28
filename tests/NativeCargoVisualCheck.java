import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;
import java.util.Map;
import aces.w900.AircraftCargoVisual;
import zombie.scripting.ScriptBucketCollection;
import zombie.scripting.ScriptManager;
import zombie.scripting.ScriptParser;
import zombie.scripting.objects.ModelScript;
import zombie.scripting.objects.ScriptModule;
import zombie.scripting.objects.VehicleScript;
import zombie.scripting.objects.VehicleTemplate;
import zombie.vehicles.BaseVehicle;

/** Checks cargo references against the actual scripts shipped by the installed aircraft packs. */
public final class NativeCargoVisualCheck {
    public static void main(String[] args) throws Exception {
        Path library = Path.of(args[1]);
        zombie.ZomboidFileSystem.instance.base.set(Path.of(args[0]).toFile());
        NativeVehicleSupport.stockTemplates(Path.of(args[0]));
        var base = (ScriptModule) NativeVehicleSupport.module;
        for (String bucketName : List.of("models", "vehicles")) {
            var bucket = ScriptManager.class.getDeclaredField(bucketName);
            bucket.setAccessible(true);
            ((ScriptBucketCollection<?>) bucket.get(ScriptManager.instance)).registerModule(base);
        }

        Path cessna = library.resolve("3794278331/mods/Cessna172/42/media/scripts/vehicles");
        var scriptsByVehicle = Map.of(
            "Cessna172", cessna.resolve("vehicle_cessna172.txt"),
            "PA18SuperCub", cessna.resolve("vehicle_pa18supercub.txt"),
            "MidwestHornet", cessna.resolve("vehicle_midwesthornet.txt"),
            "MiG29", library.resolve("3790837432/mods/MiG29Jet/42/media/scripts/vehicles/vehicle_mig29.txt"),
            "VSCRafaleB", Path.of(args[3]).resolve("VSC_RafaleB.txt"),
            "MH92Nightfang", library.resolve("3786074122/mods/AircraftMod/42/media/scripts/vehicles/vx9nj_vehicle.txt"),
            "UH1BHuey", library.resolve("3409723807/mods/UH-1BHelicopter/42.0/media/scripts/vehicles/UH1BHuey/UH1BHuey.txt"),
            "AH1SuperCobra", Path.of(args[4]).resolve("42/media/scripts/vehicles/ah1sc_vehicle.txt")
        );
        try (var files = Files.list(scriptsByVehicle.get("UH1BHuey").getParent())) {
            for (Path file : files.filter(f -> f.getFileName().toString().startsWith("template_")).sorted().toList())
                register(base, Files.readString(file));
        }
        register(base, Files.readString(Path.of(args[3]).resolve("VSC_RafaleBMotionModels.txt")));
        String trailerSource = Files.readString(Path.of(args[2]));
        register(base, trailerSource);
        for (String script : List.of("AcesW900AircraftTrailer", "AcesW900AircraftTrailerExtended")) {
            base.vehicles.getScriptMap().put(script, (VehicleScript) NativeVehicleSupport.load(trailerSource, script));
        }
        zombie.core.random.RandStandard.INSTANCE.init();
        var trailer = new BaseVehicle(null);
        trailer.setScript("Base.AcesW900AircraftTrailer");
        var expected = Map.of("Cessna172", 3, "PA18SuperCub", 3, "MidwestHornet", 4,
            "MiG29", 3, "MH92Nightfang", 5, "UH1BHuey", 7, "AH1SuperCobra", 3);
        for (var entry : scriptsByVehicle.entrySet()) {
            String script = entry.getKey();
            var source = Files.readString(entry.getValue());
            register(base, source);
            base.vehicles.getScriptMap().put(script, (VehicleScript) NativeVehicleSupport.load(source, script));
            AircraftCargoVisual.show(trailer, "Base." + script);
            if ("VSCRafaleB".equals(script)) {
                checkRafale(trailer, "AcesW900CoveredRafale");
                continue;
            }
            checkAttached(trailer, "HighwayCargo/Base." + script + "/", expected.get(script));
            var models = trailer.models.stream().filter(info -> "AcesW900Cargo".equals(info.part.getId()))
                .map(info -> info.scriptModel).toList();
            for (var model : models) {
                var resolved = ScriptManager.instance.getModelScript(model.file);
                if (resolved == null || resolved.meshName == null || resolved.textureName == null
                    || model.scale <= 0)
                    throw new AssertionError(script + " has an incomplete cargo mesh or skin reference");
            }
            if (!models.getLast().file.equals("Base.AcesW900Tiedowns" + script))
                throw new AssertionError(script + " missing compact deck tie-downs");
            System.out.println("PASS " + script + " cargo models including tie-downs: " + models.size());
        }
        AircraftCargoVisual.show(trailer, "Base.Cessna172");
        checkAttached(trailer, "HighwayCargo/Base.Cessna172/", 3);
        var original = List.copyOf(trailer.models);
        AircraftCargoVisual.show(trailer, "Base.Cessna172");
        if (!List.copyOf(trailer.models).equals(original)) throw new AssertionError("Polling rebuilt unchanged cargo");
        AircraftCargoVisual.show(trailer, "Base.MiG29");
        checkAttached(trailer, "HighwayCargo/Base.MiG29/", 3);
        AircraftCargoVisual.show(trailer, "Base.VSCRafaleB");
        checkRafale(trailer, "AcesW900CoveredRafale");
        AircraftCargoVisual.show(trailer, "Base.VSCF16Block40");
        checkF16(trailer, "Base.AcesW900TiedownsF16");
        AircraftCargoVisual.show(trailer, null);
        checkAttached(trailer, "", 0);
        base.vehicles.getScriptMap().remove("Cessna172");
        AircraftCargoVisual.show(trailer, "Base.Cessna172");
        checkAttached(trailer, "", 0);
        var extended = new BaseVehicle(null);
        extended.setScript("Base.AcesW900AircraftTrailerExtended");
        AircraftCargoVisual.show(extended, "Base.MH92Nightfang");
        checkAttached(extended, "HighwayCargo/Base.MH92Nightfang/", 5);
        if (extended.models.stream().noneMatch(info -> "Base.AcesW900TiedownsMH92NightfangExtended".equals(info.scriptModel.file)))
            throw new AssertionError("Extended deck uses the compact Nightfang layout");
        AircraftCargoVisual.show(extended, "Base.VSCF16Block40");
        checkF16(extended, "Base.AcesW900TiedownsF16Extended");
        AircraftCargoVisual.show(extended, "Base.VSCRafaleB");
        checkRafale(extended, "AcesW900PackedRafale");
        base.vehicles.getScriptMap().remove("VSCRafaleB");
        AircraftCargoVisual.show(extended, "Base.VSCRafaleB");
        checkAttached(extended, "", 0);
        checkPortableModels(trailer, false);
        checkPortableModels(extended, true);
        System.out.println("PASS native trailer components switch, clear and stay stable between polls");
    }

    private static void checkPortableModels(BaseVehicle trailer, boolean extended) {
        var part = trailer.getPartById("AcesW900Cargo");
        var groups = Map.of("cessna",2,"cub",2,"hornet",3,"mig",2,"huey",6,"nightfang",4,"cobra",2);
        for (var entry : groups.entrySet()) {
            String name = entry.getKey();
            for (int index = 1; index <= entry.getValue(); index++) part.setModelVisible(name + index,true);
            part.setModelVisible(name + "Ties",true);
            checkAttached(trailer, name, entry.getValue() + 1);
            if ("nightfang".equals(name)) {
                var tiedowns = trailer.models.stream().filter(info -> "nightfangTies".equals(info.scriptModel.id))
                    .findFirst().orElseThrow().scriptModel;
                if (!tiedowns.file.endsWith("Nightfang" + (extended ? "Extended" : "")))
                    throw new AssertionError("Incorrect Lua Nightfang model for the deck");
            }
            for (int index = 1; index <= entry.getValue(); index++) part.setModelVisible(name + index,false);
            part.setModelVisible(name + "Ties",false);
            checkAttached(trailer, "", 0);
        }
    }

    private static void checkRafale(BaseVehicle trailer, String model) {
        checkAttached(trailer, "rafale", 1);
        var cargo = trailer.models.stream().filter(info -> "AcesW900Cargo".equals(info.part.getId()))
            .findFirst().orElseThrow().scriptModel;
        var definition = ScriptManager.instance.getModelScript(cargo.file);
        if (definition == null || !model.equals(definition.meshName) || !definition.textureName.endsWith("/" + model))
            throw new AssertionError("Incorrect Rafale transport variant: " + cargo.file);
    }

    private static void checkF16(BaseVehicle trailer, String file) {
        var cargo = trailer.models.stream().filter(info -> "AcesW900Cargo".equals(info.part.getId()))
            .map(info -> info.scriptModel).toList();
        if (cargo.size() != 2 || cargo.stream().noneMatch(model -> "covered".equals(model.id))
            || cargo.stream().noneMatch(model -> "wrap".equals(model.id)
                 && model.file.endsWith(file.substring(file.indexOf('.') + 1))))
            throw new AssertionError("F-16 is missing its airframe or overbody tie-downs");
    }

    private static void checkAttached(BaseVehicle trailer, String prefix, long expected) {
        var cargo = trailer.models.stream().filter(info -> "AcesW900Cargo".equals(info.part.getId())).toList();
        if (cargo.size() != expected || cargo.stream().anyMatch(info -> !info.scriptModel.id.startsWith(prefix)))
            throw new AssertionError("Unexpected attached cargo for " + prefix);
    }

    private static void register(ScriptModule base, String source) throws Exception {
        for (var module : ScriptParser.parse(ScriptParser.stripComments(source)).children) {
            if (!"module".equals(module.type) || !"Base".equals(module.id)) continue;
            for (var block : module.children) {
                if ("model".equals(block.type)) {
                    var model = new ModelScript();
                    model.setModule(base);
                    model.InitLoadPP(block.id);
                    model.Load(block.id, NativeVehicleSupport.blockText(block));
                    base.models.getScriptMap().put(block.id, model);
                }
            }
        }
        var templates = ScriptParser.parse(ScriptParser.stripComments(source)
            .replace("template vehicle ", "highway_fixture "));
        for (var module : templates.children) {
            if (!"module".equals(module.type) || !"Base".equals(module.id)) continue;
            for (var block : module.children) {
                if (!"highway_fixture".equals(block.type)) continue;
                String definition = NativeVehicleSupport.blockText(block).replaceFirst("highway_fixture", "vehicle");
                base.vehicleTemplates.getScriptMap().put(block.id, new VehicleTemplate(base, block.id, definition));
            }
        }
    }
}
