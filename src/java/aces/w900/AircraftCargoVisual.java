package aces.w900;

import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import me.zed_0xff.zombie_buddy.Exposer.LuaClass;
import se.krka.kahlua.integration.annotations.LuaMethod;
import zombie.network.GameServer;
import zombie.scripting.ScriptManager;
import zombie.scripting.objects.ModelScript;
import zombie.scripting.objects.VehicleScript;
import zombie.vehicles.BaseVehicle;

/** Adds references to the source mod's models as components of the trailer. */
@LuaClass(name="AcesW900.AircraftCargoVisual")
public final class AircraftCargoVisual {
    private static final String PREFIX = "HighwayCargo/";
    private static final float DECK_TOP = .402f;

    private record PartModel(String part, String model) {}
    private record Airframe(float bottom, float foreOffset, boolean rootVisible, List<PartModel> parts) {}

    private static final Map<String, Airframe> AIRFRAMES = Map.of(
        "Base.Cessna172", new Airframe(-.437f, 1.6f, true, List.of(
            new PartModel("C172PropSpin", "spin"))),
        "Base.PA18SuperCub", new Airframe(-.441f, 1.15f, true, List.of(
            new PartModel("PA18PropSpin", "spin"))),
        "Base.MidwestHornet", new Airframe(-.302f, .5f, true, List.of(
            new PartModel("MWHPropSpin", "spin"), new PartModel("MWHPropSpin", "rotor"))),
        "Base.MiG29", new Airframe(-.56f, 0, true, List.of(
            new PartModel("LandingGear", "gearDown"))),
        AircraftCargoProfile.HUEY, new Airframe(.0018f, 2.1f, true, List.of(
            new PartModel("EngineDoor", "Default"), new PartModel("DoorFrontLeft", "Default"),
            new PartModel("DoorFrontRight", "Default"), new PartModel("DoorRearLeft", "Default"),
            new PartModel("DoorRearRight", "Default"))),
        AircraftCargoProfile.NIGHTFANG, new Airframe(-.21f, 0, false, List.of(
            new PartModel("VX9NJ_Airframe", "body"), new PartModel("VX9NJ_Airframe", "cockpit"),
            new PartModel("VX9NJ_Rotor", "hub"), new PartModel("VX9NJ_Rotor", "swashring"))),
        AircraftCargoProfile.COBRA, new Airframe(-.21f, 0, false, List.of(
            new PartModel("AH1SC_Airframe", "body"), new PartModel("AH1SC_Rotor", "hub")))
    );

    private AircraftCargoVisual() {}

    @LuaMethod(name="AcesW900ShowAircraftCargo", global=true)
    public static void show(BaseVehicle trailer, String script) {
        if (GameServer.server || !AircraftRoadCargo.supports(trailer, 0)) return;
        var part = trailer.getPartById("AcesW900Cargo");
        if (part == null) return;
        var style = script == null ? null : AIRFRAMES.get(script);
        var source = style == null ? null : ScriptManager.instance.getVehicle(script);
        var modelPrefix = PREFIX + script + "/";
        var existing = new ArrayList<VehicleScript.Model>();
        for (var info : trailer.models) {
            if (info.part == part && info.scriptModel.id != null && info.scriptModel.id.startsWith(PREFIX))
                existing.add(info.scriptModel);
        }
        if (source != null && !existing.isEmpty() && existing.getFirst().id.startsWith(modelPrefix)) return;
        for (var model : existing) trailer.setModelVisible(part, model, false);
        boolean f16 = AircraftCargoProfile.F16.equals(script);
        part.setModelVisible("covered", f16);
        part.setModelVisible("wrap", f16);
        boolean rafale = AircraftCargoProfile.RAFALE.equals(script)
            && ScriptManager.instance.getVehicle(script) != null;
        part.setModelVisible("rafale", rafale);
        if (source == null) return;
        for (var model : components(source, style, modelPrefix, AircraftRoadCargo.extendedDeck(trailer)))
            trailer.setModelVisible(part, model, true);
    }

    private static List<VehicleScript.Model> components(VehicleScript source, Airframe style, String prefix,
                                                       boolean extended) {
        var models = new ArrayList<VehicleScript.Model>();
        var root = source.getModel();
        if (root == null) return models;
        var base = ScriptManager.instance.getModelScript(root.file);
        if (base == null) return models;
        var paint = source.getSkinCount() > 0 ? source.getSkin(0).texture : source.getTextures().texture;
        float scale = source.getModelScale();
        float lift = DECK_TOP - style.bottom * scale * base.scale;
        boolean nightfang = AircraftCargoProfile.NIGHTFANG.equals(source.getFullName());
        // The shorter deck needs more clearance forward of the main gear for the blade stacks.
        float foreOffset = nightfang && !extended ? -1.5f : style.foreOffset;
        if (style.rootVisible) add(models, root, paint, prefix, scale, lift, foreOffset, true);
        for (var entry : style.parts) {
            var part = source.getPartById(entry.part);
            if (part == null) continue;
            var model = part.getModelById(entry.model);
            if (model != null) add(models, model, paint, prefix, scale, lift, foreOffset, false);
        }
        if (!models.isEmpty()) {
            String airframe = source.getName();
            String suffix = extended && nightfang ? "Extended" : "";
            String file = "Base.AcesW900Tiedowns" + airframe + suffix;
            if (ScriptManager.instance.getModelScript(file) != null) {
                var tiedowns = new VehicleScript.Model();
                tiedowns.file = file;
                tiedowns.id = prefix + "tiedowns";
                tiedowns.scale = 1;
                models.add(tiedowns);
            }
        }
        return models;
    }

    private static void add(List<VehicleScript.Model> models, VehicleScript.Model source, String paint,
                            String prefix, float scale, float lift, float fore, boolean root) {
        if (source.file == null) return;
        var original = ScriptManager.instance.getModelScript(source.file);
        if (original == null || original.getMeshName() == null) return;
        var module = ScriptManager.instance.getModule("Base");
        if (module == null) return;
        String aircraftName = prefix.substring(PREFIX.length(), prefix.length()-1);
        String name = "AcesW900Cargo_" + aircraftName.replace('.', '_') + "_" + models.size();
        var scripts = module.models.getScriptMap();
        if (!scripts.containsKey(name)) {
            var alias = new ModelScript();
            alias.setModule(module);
            alias.InitLoadPP(name);
            alias.meshName = original.getMeshName();
            alias.textureName = original.textureName;
            if (alias.textureName == null || alias.textureName.isBlank()) alias.textureName = paint;
            // Part rendering must use its own paint, independent of the trailer's vehicle skin.
            String shader = original.getShaderName();
            alias.shaderName = shader.equals("vsc_surface") || shader.equals("vsc_glass")
                ? shader : ModelScript.DEFAULT_SHADER_NAME;
            alias.isStatic = original.isStatic;
            alias.animationsMesh = original.animationsMesh;
            alias.postProcess = original.postProcess;
            alias.invertX = original.invertX;
            alias.scale = original.scale;
            alias.cullFace = original.cullFace;
            scripts.put(name, alias);
        }
        var model = new VehicleScript.Model();
        model.file = "Base." + name;
        model.id = prefix + models.size();
        model.scale = root ? scale : scale * source.scale;
        model.offset.set(root ? 0 : source.offset.x, lift + (root ? 0 : source.offset.y),
            fore + (root ? 0 : source.offset.z));
        model.rotate.set(source.rotate);
        models.add(model);
    }
}
