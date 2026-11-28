package aces.w900;

import java.io.*;
import java.nio.ByteBuffer;
import java.nio.channels.FileChannel;
import java.nio.charset.StandardCharsets;
import java.nio.file.*;
import java.sql.*;
import java.util.*;
import me.zed_0xff.zombie_buddy.Exposer.LuaClass;
import se.krka.kahlua.integration.annotations.LuaMethod;
import zombie.Lua.LuaManager;
import zombie.ZomboidFileSystem;
import zombie.characters.IsoPlayer;
import zombie.core.physics.Transform;
import zombie.network.packets.INetworkPacket;
import zombie.iso.*;
import zombie.network.*;
import zombie.scripting.ScriptManager;
import zombie.vehicles.*;

/** Server-owned, semitrailer cargo manifests. The world vehicle and its receipt
 * are reconciled against the stock vehicle database before handing off ownership. */
@LuaClass(name="AcesW900.AircraftRoadCargo")
public final class AircraftRoadCargo {
    private static final String AIRCRAFT = AircraftCargoProfile.F16;
    private static final String CART = "Base.TrailerVSCAmmo";
    private static final String LONG_TRAILER = "Base.AcesW900AircraftTrailerExtended";
    private static final String TRAILER = "Base.AcesW900AircraftTrailer";
    private static final String RECEIPT = "AcesW900CargoReceipt";
    private static final String KEY_PROVISIONED = "AcesW900KeyProvisioned";
    private static final int LEGACY_MAGIC = 0x56524331;
    private static final int MAGIC = 0x56524332;
    // A tile level spans three native Bullet height increments.
    private static final float LEVEL_HEIGHT = 3f * BaseVehicle.PHYSICS_Z_SCALE;
    private static final float PARKED_HEIGHT = 1.78f;
    private static final int LIMIT = 16 * 1024 * 1024;
    private static long nextPoll;
    private static String lastError;
    private static final Map<Path, Transfer> transfers = new HashMap<>();

    private enum Phase { LOADING, LOADED, PLACING, SAVING, ROLLBACK }
    private record Cargo(String script, float parkedHeight) {}
    private record Header(Phase phase, Cargo cargo) {}
    private record Manifest(Phase phase, Cargo cargo, String token, int id, int version, byte[] payload,
                            float x, float y, int level) {
        Manifest as(Phase next, int newId) { return at(next, newId, x, y, level); }
        Manifest at(Phase next, int newId, float x, float y, int level) {
            return new Manifest(next, cargo, token, newId, version, payload, x, y, level);
        }
    }
    private record Transfer(BaseVehicle vehicle, IsoChunk chunk, float x, float y, int level, long started) {}

    private AircraftRoadCargo() {}

    private static boolean authority() { return !GameClient.client && (GameServer.server || IsoWorld.instance.currentCell != null); }

    @LuaMethod(name="AcesW900EnsureTrailerKey", global=true)
    public static boolean ensureTrailerKey(BaseVehicle trailer) {
        if (GameClient.client || trailer == null || !supports(trailer, 0)
            || trailer.isRemovedFromWorld()) return true;
        // addToWorld runs the normal key roll before returning to Lua's tick.
        if (!trailer.addedToWorld || trailer.getCurrentSquare() == null) return false;
        if (Boolean.TRUE.equals(trailer.getModData().rawget(KEY_PROVISIONED))) return true;
        if (!trailer.getKeySpawned() && trailer.getCurrentKey() == null) {
            var toolbox = trailer.getPartById("AcesW900ToolboxL");
            if (toolbox == null || toolbox.getItemContainer() == null || toolbox.getDoor() == null)
                return false;
            var key = trailer.createVehicleKey();
            if (key == null || toolbox.getItemContainer().AddItem(key) == null) return false;
            // Use the same persisted flag as the native key placement paths.
            trailer.keySpawned = 1;
            toolbox.getDoor().setLocked(false);
            if (GameServer.server) {
                trailer.transmitPartDoor(toolbox);
                INetworkPacket.sendToRelative(PacketTypes.PacketType.AddInventoryItemToContainer,
                    trailer.getX(), trailer.getY(), toolbox.getItemContainer(), key);
            }
        }
        trailer.getModData().rawset(KEY_PROVISIONED, true);
        trailer.transmitModData();
        return true;
    }

    private static Path root() { return Path.of(ZomboidFileSystem.instance.getCurrentSaveDir()).toAbsolutePath(); }
    // Slots 1 and 2 are read/unload-only for trailers saved by version 0.0.5.
    static boolean supports(BaseVehicle trailer, int slot) {
        if (trailer == null || slot < 0 || slot > 2) return false;
        String script = trailer.getScriptName();
        return LONG_TRAILER.equals(script) || (slot == 0 && TRAILER.equals(script));
    }

    static boolean extendedDeck(BaseVehicle trailer) {
        return LONG_TRAILER.equals(trailer.getScriptName());
    }

    private static Path manifest(BaseVehicle trailer, int slot) {
        String suffix = slot == 0 ? "" : "-cart-" + slot;
        return root().resolve("AcesW900Cargo").resolve(trailer.getSqlId() + suffix + ".bin");
    }

    static void storeSceneAircraft(BaseVehicle trailer, BaseVehicle aircraft) throws IOException {
        if (!carrier(trailer) || !AIRCRAFT.equals(aircraft.getScriptName()) || aircraft.addedToWorld)
            throw new IOException("invalid initial aircraft cargo");
        Path path = manifest(trailer, 0);
        if (Files.exists(path)) throw new IOException("initial cargo slot already exists");
        write(path, new Manifest(Phase.LOADED, new Cargo(AIRCRAFT, PARKED_HEIGHT), UUID.randomUUID().toString(), -1,
            IsoWorld.getWorldVersion(), snapshot(aircraft),
            trailer.getX(), trailer.getY(), level(trailer)));
    }

    static byte[] snapshot(BaseVehicle vehicle) throws IOException {
        var buffer = ByteBuffer.allocate(LIMIT);
        vehicle.save(buffer, false);
        return Arrays.copyOf(buffer.array(), buffer.position());
    }

    static BaseVehicle restore(IsoCell cell, byte[] payload, int version, String script) throws IOException {
        if (ScriptManager.instance.getVehicle(script) == null) throw new IOException("missing cargo script " + script);
        var buffer = ByteBuffer.wrap(payload);
        if (!(IsoObject.factoryFromFileInput(cell, buffer) instanceof BaseVehicle vehicle))
            throw new IOException("cargo is not a vehicle");
        vehicle.load(buffer, version, false);
        if (buffer.hasRemaining() || !script.equals(vehicle.getScriptName()))
            throw new IOException("invalid vehicle cargo");
        vehicle.setScript(script);
        return vehicle;
    }

    static void discardSceneAircraft(BaseVehicle trailer) throws IOException {
        Files.deleteIfExists(manifest(trailer, 0));
    }

    private static boolean carrier(BaseVehicle trailer) {
        return authority() && trailer != null && supports(trailer, 0)
            && trailer.getSqlId() > 0 && present(trailer, trailer.chunk);
    }

    private static int level(BaseVehicle trailer) {
        return trailer.getCurrentSquare().getZ();
    }

    private static boolean canTransfer(IsoPlayer player, BaseVehicle trailer) {
        if (!carrier(trailer) || trailer.getCurrentSquare() == null || !trailer.isStopped()
            || !near(player, trailer.getX(), trailer.getY(), level(trailer), 11)) return false;
        BaseVehicle tractor = trailer.getVehicleTowedBy();
        return tractor == null || tractor.isStopped();
    }

    private static Header readHeader(DataInputStream in, int slot) throws IOException {
        int magic = in.readInt();
        if (magic != MAGIC && magic != LEGACY_MAGIC) throw new IOException("road cargo format");
        var phase = Phase.valueOf(in.readUTF());
        if (magic == LEGACY_MAGIC)
            return new Header(phase, slot == 0 ? new Cargo(AIRCRAFT, PARKED_HEIGHT) : new Cargo(CART, .55f));
        var cargo = new Cargo(in.readUTF(), in.readFloat());
        if ((slot == 0 ? AircraftCargoProfile.find(cargo.script) == null : !CART.equals(cargo.script))
            || !validHeight(cargo.parkedHeight)) throw new IOException("invalid road cargo type or height");
        return new Header(phase, cargo);
    }

    private static Manifest read(Path file) throws IOException {
        if (!Files.exists(file)) return null;
        try (var in = new DataInputStream(Files.newInputStream(file))) {
            var header = readHeader(in, file.getFileName().toString().contains("-cart-") ? 1 : 0);
            var token = in.readUTF();
            int id = in.readInt();
            int version = in.readInt();
            float x = in.readFloat(), y = in.readFloat();
            int level = in.readInt();
            int size = in.readInt();
            if (size <= 0 || size > LIMIT) throw new IOException("road cargo size");
            byte[] bytes = in.readNBytes(size);
            if (bytes.length != size || in.read() != -1) throw new IOException("road cargo length");
            return new Manifest(header.phase, header.cargo, token, id, version, bytes, x, y, level);
        }
    }

    private static void write(Path file, Manifest row) throws IOException {
        Files.createDirectories(file.getParent());
        Path temporary = Files.createTempFile(file.getParent(), "cargo-", ".tmp");
        try {
            try (var out = new DataOutputStream(Files.newOutputStream(temporary))) {
                out.writeInt(MAGIC);
                out.writeUTF(row.phase.name());
                out.writeUTF(row.cargo.script);
                out.writeFloat(row.cargo.parkedHeight);
                out.writeUTF(row.token);
                out.writeInt(row.id);
                out.writeInt(row.version);
                out.writeFloat(row.x);
                out.writeFloat(row.y);
                out.writeInt(row.level);
                out.writeInt(row.payload.length);
                out.write(row.payload);
            }
            try (var channel = FileChannel.open(temporary, StandardOpenOption.WRITE)) { channel.force(true); }
            Files.move(temporary, file, StandardCopyOption.ATOMIC_MOVE, StandardCopyOption.REPLACE_EXISTING);
        } finally {
            Files.deleteIfExists(temporary);
        }
    }

    private static boolean durable(int id, String receipt) throws SQLException, IOException {
        var db = root().resolve("vehicles.db");
        if (id < 1 || !Files.isRegularFile(db)) throw new IOException("world vehicle database unavailable");
        try (var conn = DriverManager.getConnection("jdbc:sqlite:" + db.toUri() + "?mode=ro");
             var query = conn.prepareStatement(receipt == null ? "SELECT 1 FROM vehicles WHERE id=?"
                 : "SELECT 1 FROM vehicles WHERE id=? AND instr(data, ?) > 0")) {
            query.setQueryTimeout(1);
            query.setInt(1, id);
            if (receipt != null) query.setBytes(2, receipt.getBytes(StandardCharsets.UTF_8));
            try (var result = query.executeQuery()) { return result.next(); }
        }
    }

    private static boolean present(BaseVehicle v, IsoChunk chunk) {
        return !v.isRemovedFromWorld() && chunk != null && chunk.vehicles.contains(v)
            && VehicleManager.instance.getVehicleByID(v.getId()) == v
            && VehiclesDB2.instance.isVehicleLoaded(v);
    }

    private static boolean gone(Transfer t) {
        BaseVehicle v = t.vehicle;
        return v.isRemovedFromWorld() && !t.chunk.vehicles.contains(v)
            && VehicleManager.instance.getVehicleByID(v.getId()) != v
            && !VehiclesDB2.instance.isVehicleLoaded(v);
    }

    static IsoGridSquare square(int x, int y, int level) {
        return GameServer.server
            ? ServerMap.instance.getGridSquare(x, y, level)
            : IsoWorld.instance.currentCell.getGridSquare(x, y, level);
    }

    private static boolean near(IsoPlayer player, double x, double y, int level, double distance) {
        return player != null && !player.isDead() && player.getVehicle() == null
            && player.getCurrentSquare() != null && player.getCurrentSquare().getZ() == level
            && Math.hypot(player.getX() - x, player.getY() - y) <= distance;
    }

    private static boolean usable(IsoGridSquare s) {
        return s != null && s.getChunk() != null && s.TreatAsSolidFloor()
            && !s.isWaterSquare() && !s.isSolid() && !s.isSolidTrans() && s.isFree(false)
            && s.getMovingObjects().isEmpty();
    }

    private static boolean clearance(int x, int y, int level, double heading, AircraftCargoProfile.Footprint footprint) {
        // Full unloaded footprint, including neighboring chunk boundaries.
        double direction = Math.toRadians(heading);
        double sin = Math.sin(direction), cos = Math.cos(direction);
        double halfLength = footprint.halfLength(), halfWidth = footprint.halfWidth();
        int radius = (int)Math.ceil(Math.hypot(halfLength, halfWidth));
        for (int dy = -radius; dy <= radius; dy++) {
            for (int dx = -radius; dx <= radius; dx++) {
                if (Math.abs(dx * sin + dy * cos) > halfLength || Math.abs(dx * cos - dy * sin) > halfWidth) continue;
                IsoGridSquare s = square(x + dx, y + dy, level);
                if (!usable(s) || s.isVehicleIntersecting() || s.hasNonHoppableWall(true)
                    || s.hasNonHoppableWall(false)) return false;
            }
        }
        return true;
    }

    private static boolean installed(Transfer t) {
        BaseVehicle v = t.vehicle;
        var position = v.getCurrentSquare();
        float aboveFloor = v.jniTransform.origin.y - t.level * LEVEL_HEIGHT;
        return present(v, t.chunk) && (GameServer.server || v.getController() != null) && position != null
            && position.getZ() == t.level && Math.floor(v.getZ()) == t.level
            && Math.hypot(v.getX() - t.x, v.getY() - t.y) < .6
            && position.TreatAsSolidFloor() && !position.isWaterSquare()
            && validHeight(aboveFloor);
    }

    private static boolean validHeight(float height) {
        return height >= .04f && height < LEVEL_HEIGHT - .06f;
    }

    private static void reportPlacement(Transfer t) {
        BaseVehicle vehicle = t.vehicle;
        IsoGridSquare sq = vehicle.getCurrentSquare();
        float height = vehicle.jniTransform.getOrigin().y;
        System.err.println(String.format(Locale.ROOT,
            "[Aces W900 Cargo] Rolling back placement: expected (%f, %f, %d), got (%f, %f, %f), grid %s, physics %f, registered %b",
            t.x, t.y, t.level, vehicle.getX(), vehicle.getY(), vehicle.getZ(),
            sq == null ? "unavailable" : Integer.toString(sq.getZ()), height, present(vehicle, t.chunk)));
    }

    private static Transfer recovered(Manifest row) {
        for (BaseVehicle vehicle : IsoWorld.instance.currentCell.getVehicles()) {
            if (vehicle.getSqlId() != row.id || !row.token.equals(vehicle.getModData().rawget(RECEIPT))) continue;
            IsoGridSquare square = vehicle.getCurrentSquare();
            if (square != null) return new Transfer(vehicle, vehicle.chunk, row.x, row.y, row.level, System.nanoTime());
        }
        return null;
    }

    private static Manifest refresh(Path path) throws Exception {
        Manifest row = read(path);
        if (row == null || row.phase == Phase.LOADED) return row;
        Transfer transfer = transfers.get(path);
        boolean exists = durable(row.id, row.phase == Phase.LOADING ? null : row.token);
        switch (row.phase) {
            case LOADING:
                // If interrupted before stock removal commits, preserve the backup and
                // keep the wagon locked until the source can be reconciled.
                if (!exists && (transfer == null || gone(transfer))) {
                    row = row.as(Phase.LOADED, -1);
                    write(path, row);
                    transfers.remove(path);
                }
                break;
            case PLACING:
                if (transfer == null) {
                    // A vehicle which made it to disk belongs to the world. Otherwise the
                    // original manifest remains available as the only copy.
                    if (exists) {
                        Transfer restored = recovered(row);
                        if (restored == null) return row;
                        if (installed(restored)) { Files.delete(path); return null; }
                        row = row.as(Phase.ROLLBACK, row.id);
                        write(path, row);
                        transfers.put(path, restored);
                        restored.vehicle.permanentlyRemove();
                    } else {
                        row = row.as(Phase.LOADED, -1);
                        write(path, row);
                    }
                } else if (System.nanoTime() - transfer.started >= 500_000_000L) {
                    if (installed(transfer)) {
                        row = row.as(Phase.SAVING, row.id);
                        write(path, row);
                        VehiclesDB2.instance.updateVehicle(transfer.vehicle);
                    } else {
                        row = row.as(Phase.ROLLBACK, row.id);
                        write(path, row);
                        reportPlacement(transfer);
                        transfer.vehicle.permanentlyRemove();
                    }
                }
                break;
            case SAVING:
                if (transfer != null && !installed(transfer)) {
                    row = row.as(Phase.ROLLBACK, row.id);
                    write(path, row);
                    reportPlacement(transfer);
                    transfer.vehicle.permanentlyRemove();
                } else if (exists) {
                    Files.delete(path);
                    transfers.remove(path);
                    return null;
                } else if (transfer == null) {
                    row = row.as(Phase.LOADED, -1);
                    write(path, row);
                }
                break;
            case ROLLBACK:
                if (exists && transfer == null) {
                    Transfer restored = recovered(row);
                    if (restored == null) return row;
                    transfers.put(path, restored);
                    restored.vehicle.permanentlyRemove();
                }
                if (!exists && (transfer == null || gone(transfer))) {
                    row = row.as(Phase.LOADED, -1);
                    write(path, row);
                    transfers.remove(path);
                }
                break;
            default: break;
        }
        return row;
    }

    @LuaMethod(name="AcesW900CargoStatus", global=true)
    public static String status(IsoPlayer player, BaseVehicle trailer, int slot) {
        if (!supports(trailer, slot)) return "unavailable";
        if (!carrier(trailer) || trailer.getCurrentSquare() == null
            || !near(player, trailer.getX(), trailer.getY(), level(trailer), 11)) return "tooFar";
        try {
            var row = refresh(manifest(trailer, slot));
            if (row == null) return "empty";
            return row.phase == Phase.LOADED ? row.token : "busy";
        } catch (Exception ex) { return failure(ex); }
    }

    @LuaMethod(name="AcesW900CargoView", global=true)
    public static String view(IsoPlayer player, BaseVehicle trailer) {
        if (!carrier(trailer) || player == null || player.isDead()
            || Math.hypot(player.getX()-trailer.getX(), player.getY()-trailer.getY()) > 58) return "tooFar";
        try {
            Path file = manifest(trailer, 0);
            if (!Files.exists(file)) return "empty";
            try (var in = new DataInputStream(Files.newInputStream(file))) {
                var header = readHeader(in, 0);
                if (header.phase == Phase.LOADED) return cargoView(header.cargo);
            }
            // Steady-state viewing reads only the header, never the vehicle snapshot.
            var row = refresh(file);
            if (row == null) return "empty";
            return row.phase == Phase.LOADED || row.phase == Phase.ROLLBACK ? cargoView(row.cargo) : "pending";
        } catch (Exception ex) { return failure(ex); }
    }

    private static String cargoView(Cargo cargo) {
        return "loaded:" + cargo.script;
    }

    @LuaMethod(name="AcesW900CargoLoad", global=true)
    public static String load(IsoPlayer player, BaseVehicle trailer, BaseVehicle v, int slot) {
        if (slot != 0 || !supports(trailer, 0)) return "unavailable";
        if (!canTransfer(player, trailer)) return "stop";
        int level = level(trailer);
        if (!AircraftCargoProfile.isTransportAircraft(v)
            || !near(player, v.getX(), v.getY(), level, 12)
            || Math.hypot(v.getX()-trailer.getX(), v.getY()-trailer.getY()) > 15
            || v.getCurrentSquare() == null || v.getCurrentSquare().getZ() != level
            || Math.floor(v.getZ()) != level || !v.isStopped() || v.isEngineRunning()
            || v.isEngineStarted() || v.getVehicleTowing() != null || v.getVehicleTowedBy() != null
            || !v.getCurrentSquare().TreatAsSolidFloor() || v.getCurrentSquare().isWaterSquare()
            || !AircraftCargoProfile.parked(v) || !present(v, v.chunk)) return "unsafeAircraft";
        for (int seat = 0; seat < v.getMaxPassengers(); seat++) {
            if (v.isSeatOccupied(seat)) return "unsafeAircraft";
        }
        float parkedHeight = v.getWorldTransform(new Transform()).origin.y - level * LEVEL_HEIGHT;
        if (!validHeight(parkedHeight)) return "unsafeAircraft";
        var cargo = new Cargo(v.getScriptName(), AIRCRAFT.equals(v.getScriptName()) ? PARKED_HEIGHT : parkedHeight);
        Path path = manifest(trailer, 0);
        try {
            if (refresh(path) != null) return "busy";
            if (!durable(trailer.getSqlId(), null) || !durable(v.getSqlId(), null)) return "busy";
            var row = new Manifest(Phase.LOADING, cargo, UUID.randomUUID().toString(),
                v.getSqlId(), IsoWorld.getWorldVersion(), snapshot(v),
                v.getX(), v.getY(), level);
            write(path, row);
            transfers.put(path, new Transfer(v, v.chunk, v.getX(), v.getY(), level, System.nanoTime()));
            v.permanentlyRemove();
            return "busy";
        } catch (Exception ex) { return failure(ex); }
    }

    @LuaMethod(name="AcesW900CargoUnload", global=true)
    public static String unload(IsoPlayer player, BaseVehicle trailer, String token, int side, int slot) {
        if (!supports(trailer, slot)) return "unavailable";
        if (!canTransfer(player, trailer)) return "stop";
        if (side < -1 || side > 1) return "unsafeGround";
        var axis = trailer.getForwardVector(new org.joml.Vector3f());
        double horizontal = Math.hypot(axis.x, axis.z);
        if (horizontal < .9 || !Double.isFinite(horizontal)) return "unsafeGround";
        double dx = axis.x/horizontal, dy = axis.z/horizontal;
        double heading = Math.toDegrees(Math.atan2(dx, dy));
        boolean extended = extendedDeck(trailer);
        int level = level(trailer);
        Path path = manifest(trailer, slot);
        try {
            var row = refresh(path);
            if (row == null) return "empty";
            if (row.phase != Phase.LOADED || !row.token.equals(token)) return "busy";
            if (ScriptManager.instance.getVehicle(row.cargo.script) == null) return "missingAircraft";
            var footprint = slot == 0 ? AircraftCargoProfile.find(row.cargo.script) : AircraftCargoProfile.CART;
            double aft = side == 0 ? (slot != 0 ? 11 : Math.max(17, (extended ? 9 : 7.5) + footprint.halfLength()))
                : (slot == 0 ? 0 : 4.6);
            double lateral = side * (slot != 0 ? 5 : Math.max(extended ? 12 : 10, 3.5 + footprint.halfWidth()));
            int x = (int)Math.floor(trailer.getX() - aft*dx - lateral*dy);
            int y = (int)Math.floor(trailer.getY() - aft*dy + lateral*dx);
            if (!near(player, x+.5, y+.5, level, 18) || !clearance(x, y, level, heading, footprint)) return "unsafeGround";
            IsoGridSquare s = square(x, y, level);
            BaseVehicle v = restore(s.getCell(), row.payload, row.version, row.cargo.script);
            Object verifier = LuaManager.env.rawget("VSCVerifyVehicleTransportPayload");
            if (verifier != null) {
                Object[] checked = LuaManager.thread.pcall(verifier, new Object[]{row.payload, row.version, s, v});
                if (checked.length < 2 || !Boolean.TRUE.equals(checked[0]) || !Boolean.TRUE.equals(checked[1]))
                    return failure(new IOException("Core could not verify the restored cargo payload"));
            }
            // Move the original 0.0.13 card on its first unload. Player cargo
            // has a receipt after placement and retains the player's key state.
            if (AIRCRAFT.equals(row.cargo.script) && RoadsideConvoy.isSceneVehicle(trailer) && v.getModData().rawget(RECEIPT) == null)
                RoadsideConvoy.moveOriginalCardToIgnition(v);
            v.getModData().rawset(RECEIPT, token);
            v.getModData().rawset("VSCFlightState", null);
            v.setPreviouslyEntered(true);
            v.setX(x + .5f);
            v.setY(y + .5f);
            v.setZ(level);
            float parkedHeight = level * LEVEL_HEIGHT + row.cargo.parkedHeight;
            v.savedPhysicsZ = parkedHeight;
            v.savedRot.rotationY((float)Math.toRadians(heading));
            v.jniTransform.setRotation(v.savedRot);
            v.chunk = s.getChunk();
            v.setCurrentSquare(s);
            // Allocate the stock persistent ID before the object is published to the world.
            VehiclesDB2.instance.setVehicleLoaded(v);
            VehiclesDB2.instance.setVehicleUnloaded(v);
            write(path, row.at(Phase.PLACING, v.getSqlId(), v.getX(), v.getY(), level));
            var job = new Transfer(v, v.chunk, v.getX(), v.getY(), level, System.nanoTime());
            transfers.put(path, job);
            try {
                v.chunk.vehicles.add(v);
                v.addToWorld();
                Transform parked = v.getWorldTransform(new Transform());
                parked.origin.y = parkedHeight;
                v.setWorldTransform(parked);
                v.setZ(level);
                v.setCurrentSquare(s);
                if (!installed(job)) throw new IOException("vehicle world registration failed");
                // The stock properties packet also carries the ignition item.
                if (GameServer.server && slot == 0 && v.isKeysInIgnition()) v.transmitAlarmed();
            } catch (Exception ex) {
                write(path, row.at(Phase.ROLLBACK, v.getSqlId(), job.x, job.y, level));
                v.permanentlyRemove();
                return failure(ex);
            }
            return "busy";
        } catch (Exception ex) { return failure(ex); }
    }

    @LuaMethod(name="AcesW900CargoTick", global=true)
    public static void tick() {
        if (!authority() || transfers.isEmpty() || System.nanoTime() < nextPoll) return;
        nextPoll = System.nanoTime() + 500_000_000L;
        Path directory = root().resolve("AcesW900Cargo");
        for (Path path : new ArrayList<>(transfers.keySet())) {
            var transfer = transfers.get(path);
            if (!directory.equals(path.getParent())) { transfers.remove(path); continue; }
            if (System.nanoTime() - transfer.started < 500_000_000L) continue;
            try {
                if (refresh(path) == null) transfers.remove(path);
            } catch (Exception ex) {
                failure(ex);
            }
        }
    }

    private static String failure(Exception ex) {
        String detail = ex.toString();
        if (!detail.equals(lastError)) {
            lastError = detail;
            System.err.println("[Aces W900 Cargo] " + detail);
        }
        return "error";
    }
}
