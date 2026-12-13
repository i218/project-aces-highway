import java.nio.file.Files;
import java.nio.file.Path;
import java.util.EnumSet;
import java.util.List;
import jassimp.AiPostProcessSteps;
import jassimp.Jassimp;
import jassimp.JassimpLibraryLoader;
import org.lwjgl.glfw.GLFW;
import org.lwjgl.opengl.GL;
import org.lwjgl.opengl.GL20;
import zombie.core.skinnedmodel.model.VertexBufferObject;
import zombie.core.skinnedmodel.model.jassimp.ImportedStaticMesh;

/** Compare the actual game importer's vertex layout with the linked Highway shaders. */
public final class NativeHighwayMaterialCheck {
    private static int uvAttribute(Path mesh) throws Exception {
        var scene = Jassimp.importFile(mesh.toString(), EnumSet.of(AiPostProcessSteps.MAKE_LEFT_HANDED,
            AiPostProcessSteps.TRIANGULATE, AiPostProcessSteps.JOIN_IDENTICAL_VERTICES));
        if (scene.getMeshes().size() != 1) throw new AssertionError("Expected one static mesh: " + mesh);
        var imported = new ImportedStaticMesh(scene.getMeshes().getFirst());
        var vertices = ImportedStaticMesh.class.getDeclaredField("verticesUnskinned");
        vertices.setAccessible(true);
        var array = (VertexBufferObject.VertexArray) vertices.get(imported);
        int uv = array.format.indexOf(VertexBufferObject.VertexType.TextureCoordArray);
        if (uv < 0 || array.format.getElement(uv).byteSize != 8)
            throw new AssertionError("Missing two-component UV: " + mesh);
        return uv;
    }

    private static int compile(int type, Path file) throws Exception {
        int shader = GL20.glCreateShader(type);
        GL20.glShaderSource(shader, Files.readString(file));
        GL20.glCompileShader(shader);
        if (GL20.glGetShaderi(shader, GL20.GL_COMPILE_STATUS) == 0)
            throw new AssertionError(file + ": " + GL20.glGetShaderInfoLog(shader));
        return shader;
    }

    private static void verify(Path media, String name, List<String> meshes) throws Exception {
        var directory = media.resolve("shaders");
        int vertex = compile(GL20.GL_VERTEX_SHADER, directory.resolve(name + "_static.vert"));
        int fragment = compile(GL20.GL_FRAGMENT_SHADER, directory.resolve(name + ".frag"));
        int program = GL20.glCreateProgram();
        try {
            GL20.glAttachShader(program, vertex);
            GL20.glAttachShader(program, fragment);
            GL20.glLinkProgram(program);
            if (GL20.glGetProgrami(program, GL20.GL_LINK_STATUS) == 0)
                throw new AssertionError(name + ": " + GL20.glGetProgramInfoLog(program));
            int shaderUv = GL20.glGetAttribLocation(program, "uv");
            for (String mesh : meshes) {
                int meshUv = uvAttribute(media.resolve("models_X").resolve(mesh + ".x"));
                if (shaderUv != meshUv)
                    throw new AssertionError(mesh + " binds UV " + meshUv + " but " + name + " reads " + shaderUv);
                System.out.println("PASS " + mesh + ": native import and " + name + " agree on UV slot " + meshUv);
            }
        } finally {
            GL20.glDeleteProgram(program);
            GL20.glDeleteShader(vertex);
            GL20.glDeleteShader(fragment);
        }
    }

    public static void main(String[] args) throws Exception {
        System.setProperty("org.lwjgl.librarypath", Path.of(args[0]).toAbsolutePath().toString());
        Jassimp.setLibraryLoader(new JassimpLibraryLoader() {
            @Override public void loadLibrary() {
                System.loadLibrary("jassimp64");
            }
        });
        if (!GLFW.glfwInit()) throw new AssertionError("GLFW unavailable");
        GLFW.glfwWindowHint(GLFW.GLFW_VISIBLE, GLFW.GLFW_FALSE);
        long window = GLFW.glfwCreateWindow(64, 64, "Highway material layout", 0, 0);
        try {
            if (window == 0) throw new AssertionError("Hidden OpenGL context unavailable");
            GLFW.glfwMakeContextCurrent(window);
            GL.createCapabilities();
            Path media = Path.of(args[1]);
            verify(media, "vsc_highway_opaque",
                List.of("AcesHighwayDualWheel", "AcesW900CoveredF16", "AcesW900AssembledF16", "AcesW900PackedF16",
                    "AcesW900PackedF16Standard", "AcesW900AircraftDeckLidLClosed", "AcesW900AircraftDeckLidROpen",
                    "AcesW900ExtendedDeckLidLOpen", "AcesW900ExtendedDeckLidRClosed"));
            verify(media, "vsc_highway_lamps",
                List.of("AcesW900AircraftDeckMarkers", "AcesW900AircraftDeckStops",
                    "AcesW900ExtendedDeckMarkers", "AcesW900ExtendedDeckStops"));
        } finally {
            if (window != 0) GLFW.glfwDestroyWindow(window);
            GLFW.glfwTerminate();
        }
    }
}
