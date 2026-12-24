/*
 * SPDX-License-Identifier: LGPL-2.1-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop
 */

namespace Marble {

// What the create pack needs: making a picture, a song or a video and keeping the file where the person can find it.
public interface CreateProvider : Object {
    // kind is "picture", "music" or "video"; args are the tool's arguments. Returns the path of the file it saved.
    public abstract async string create (string kind, Json.Object args, Cancellable? cancel) throws Error;
    // Puts a file this pack made in the trash
    public abstract async void discard (string path) throws Error;
}

// create.picture, create.music, create.video (act, undoable): each asks the model service to make something, which takes the
// computer's graphics for a while, so the card asks every time. The file is saved in a folder the person chose and the undo puts it
// in the trash.
public class CreatePack : ToolPack {
    public override string id { get { return "create"; } }

    public override void register_tools (ToolRegistry registry) throws ToolError {
        registry.add (new CreateTool ("create.picture", "Make a picture from a description and save it.",
            "{\"type\":\"object\",\"properties\":{\"prompt\":{\"type\":\"string\"},\"width\":{\"type\":\"integer\"},\"height\":{\"type\":\"integer\"}},\"required\":[\"prompt\"]}"));
        registry.add (new CreateTool ("create.music", "Make a piece of music from a description (and lyrics, if it has a voice) and save it.",
            "{\"type\":\"object\",\"properties\":{\"prompt\":{\"type\":\"string\"},\"lyrics\":{\"type\":\"string\"},\"seconds\":{\"type\":\"integer\"}},\"required\":[\"prompt\"]}"));
        registry.add (new CreateTool ("create.video", "Make a short video from a description and save it.",
            "{\"type\":\"object\",\"properties\":{\"prompt\":{\"type\":\"string\"},\"width\":{\"type\":\"integer\"},\"height\":{\"type\":\"integer\"},\"seconds\":{\"type\":\"integer\"}},\"required\":[\"prompt\"]}"));
    }
}

class CreateTool : Tool {
    public override bool undoable { get { return true; } }

    public CreateTool (string name, string description, string schema) {
        string[] perms = { "create.write" };
        Object (name: name, description: description, schema: schema, tier: ToolTier.ACT, permissions: perms);
    }

    private string kind () {
        return name.substring ("create.".length);
    }

    public override async ToolResult execute (ToolContext ctx, Json.Object args) throws Error {
        if (!args.has_member ("prompt") || args.get_string_member ("prompt").strip () == "") throw new ToolError.BAD_ARGUMENTS ("prompt is missing");
        var path = yield ((CreateProvider) ctx.capability ("create.write")).create (kind (), args, ctx.cancel);
        var r = new ToolResult ("Saved as %s.".printf (path));
        r.undo_data = new Variant.string (path);
        r.summary = _("Saved %s").printf (Path.get_basename (path));
        return r;
    }

    public override async void undo (ToolContext ctx, Json.Object args, ToolResult done) throws Error {
        if (done.undo_data == null) throw new ToolError.FAILED ("It cannot be taken back.");
        yield ((CreateProvider) ctx.capability ("create.write")).discard (done.undo_data.get_string ());
    }

    public override string describe (Json.Object args) {
        var prompt = args.has_member ("prompt") ? args.get_string_member ("prompt") : "";
        if (prompt.char_count () > 80) prompt = prompt.substring (0, prompt.index_of_nth_char (80)) + "\u2026";
        switch (kind ()) {
            case "picture": return _("Make a picture: %s").printf (prompt);
            case "music": return _("Make music: %s").printf (prompt);
            default: return _("Make a video: %s").printf (prompt);
        }
    }
}

// The create pack over the model service (oculus-models): POST /oculus/v1/{images,music,videos}/generate. The file goes in
// output_dir under a name made from the description.
public class ModelsCreate : Object, CreateProvider {
    public ModelsClient client { get; construct; }
    public string output_dir { get; construct; }

    public ModelsCreate (ModelsClient client, string output_dir) {
        Object (client: client, output_dir: output_dir);
    }

    private static int number (Json.Object args, string key, int fallback, int low, int high) {
        if (!args.has_member (key)) return fallback;
        var node = args.get_member (key);
        int64 v = node.get_value_type () == typeof (int64) ? node.get_int () : (node.get_value_type () == typeof (double) ? (int64) node.get_double () : fallback);
        return (int) v.clamp (low, high);
    }

    // The request the service gets, with the sizes and lengths kept to what it accepts
    public static Json.Object request_for (string kind, Json.Object args, out string route) throws ToolError {
        var prompt = args.get_string_member ("prompt").strip ();
        var req = new Json.Object ();
        switch (kind) {
            case "music":
                route = "music/generate";
                req.set_string_member ("caption", prompt);
                if (args.has_member ("lyrics")) req.set_string_member ("lyrics", args.get_string_member ("lyrics"));
                req.set_int_member ("duration", number (args, "seconds", 30, 5, 180));
                break;
            case "video":
                route = "videos/generate";
                req.set_string_member ("prompt", prompt);
                req.set_int_member ("width", number (args, "width", 512, 256, 1024) / 8 * 8);
                req.set_int_member ("height", number (args, "height", 320, 256, 1024) / 8 * 8);
                // 16 frames a second: seconds * 16 + 1, at most the service's 241
                req.set_int_member ("video_frames", number (args, "seconds", 2, 1, 15) * 16 + 1);
                req.set_int_member ("fps", 16);
                break;
            case "picture":
                route = "images/generate";
                req.set_string_member ("prompt", prompt);
                req.set_int_member ("width", number (args, "width", 768, 256, 2048) / 8 * 8);
                req.set_int_member ("height", number (args, "height", 768, 256, 2048) / 8 * 8);
                break;
            default:
                throw new ToolError.BAD_ARGUMENTS ("Cannot make a %s.".printf (kind));
        }
        return req;
    }

    private static string extension (string content_type) {
        var type = content_type.split (";")[0].strip ().down ();
        switch (type) {
            case "image/png": return "png";
            case "image/jpeg": return "jpg";
            case "video/webm": return "webm";
            case "audio/mpeg": return "mp3";
            case "audio/wav":
            case "audio/x-wav": return "wav";
            default: return "bin";
        }
    }

    // "a-red-fox-in-snow-20261223-101500.png": the words of the description, then the time, so nothing is overwritten
    public static string file_name (string prompt, string ext) {
        var slug = new StringBuilder ();
        bool dash = true;
        unichar c;
        for (var i = 0; prompt.down ().get_next_char (ref i, out c) && slug.len < 40;) {
            if (c.isalnum ()) {
                slug.append_unichar (c);
                dash = false;
            } else if (!dash) {
                slug.append_c ('-');
                dash = true;
            }
        }
        var base_name = slug.str.strip ().replace (" ", "-");
        while (base_name.has_suffix ("-")) base_name = base_name.substring (0, base_name.length - 1);
        if (base_name == "") base_name = "created";
        return "%s-%s.%s".printf (base_name, new DateTime.now_local ().format ("%Y%m%d-%H%M%S"), ext);
    }

    public async string create (string kind, Json.Object args, Cancellable? cancel) throws Error {
        string route;
        var req = request_for (kind, args, out route);
        var made = yield client.generate_media (route, req, cancel);
        DirUtils.create_with_parents (output_dir, 0755);
        var file = File.new_for_path (Path.build_filename (output_dir, file_name (args.get_string_member ("prompt"), extension (made.content_type))));
        yield file.replace_contents_bytes_async (made.bytes, null, false, FileCreateFlags.NONE, cancel, null);
        return file.get_path ();
    }

    public async void discard (string path) throws Error {
        // Only what this pack made, in its own folder
        var real = Posix.realpath (path);
        var root = Posix.realpath (output_dir);
        if (real == null || root == null || !real.has_prefix (root + "/")) throw new IOError.PERMISSION_DENIED ("That file is not one that was made here.");
        yield File.new_for_path (real).trash_async (Priority.DEFAULT);
    }
}

}
