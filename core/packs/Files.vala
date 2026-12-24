/*
 * SPDX-License-Identifier: LGPL-2.1-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop
 */

namespace Marble {

// What the files pack needs: the person's files inside the folders the app was given. Every path is absolute and has already been
// checked against the granted folders by the pack; a provider checks again where the file system can say more (links).
public interface FilesProvider : Object {
    // One line for each file or folder, folders first
    public abstract async string list (string folder) throws Error;
    // The text of a text file (cut at max_chars); a file that is not text is an error
    public abstract async string read (string path, int max_chars) throws Error;
    // Gives the file another name in the same folder; returns the new path
    public abstract async string rename (string path, string new_name) throws Error;
    // Moves the file into a folder; returns the new path. Nothing is replaced.
    public abstract async string move (string path, string folder) throws Error;
    // Puts the file in the trash (never deletes it)
    public abstract async void trash (string path) throws Error;
    // Takes the file that was at this path back out of the trash
    public abstract async void restore (string original_path) throws Error;
}

// files.list, files.read inside the folders the person granted the app (read); files.rename, files.move, files.trash (act, undoable).
// Trash is the trash: there is no tool that deletes for good, and a file outside the granted folders cannot be named at all,
// because the tool declares only the permissions of those folders ("files:/home/me/Documents", "files.write:/home/me/Documents").
public class FilesPack : ToolPack {
    public override string id { get { return "files"; } }
    // The folders the person granted this app, as absolute paths
    public string[] folders { get; construct; }
    // Registered for every folder's permissions when set
    public FilesProvider? provider { get; set; default = null; }

    public FilesPack (string[] folders) {
        Object (folders: folders);
    }

    public override void register_tools (ToolRegistry registry) throws ToolError {
        if (folders.length == 0) throw new ToolError.BAD_DECLARATION ("The files pack needs at least one folder.");
        string[] reads = {}, writes = {};
        foreach (var f in folders) {
            var norm = FilesTool.normalize (f);
            if (norm == null || norm == "/") throw new ToolError.BAD_DECLARATION ("%s is not a folder that can be granted.", f);
            reads += "files:" + norm;
            writes += "files.write:" + norm;
            if (provider != null) {
                registry.provide ("files:" + norm, provider);
                registry.provide ("files.write:" + norm, provider);
            }
        }
        var folder_schema = "{\"type\":\"object\",\"properties\":{\"folder\":{\"type\":\"string\"}},\"required\":[\"folder\"]}";
        var path_schema = "{\"type\":\"object\",\"properties\":{\"path\":{\"type\":\"string\"}},\"required\":[\"path\"]}";
        var list = new FilesTool ("files.list", "List the files and folders in one of the person's folders.", folder_schema, ToolTier.READ, reads);
        list.taint_source = "the file names";
        registry.add (list);
        var read = new FilesTool ("files.read", "Read the text of a text file in one of the person's folders.", path_schema, ToolTier.READ, reads);
        read.taint_source = "a file";
        registry.add (read);
        registry.add (new FilesTool ("files.rename", "Give a file another name in the same folder.",
            "{\"type\":\"object\",\"properties\":{\"path\":{\"type\":\"string\"},\"new_name\":{\"type\":\"string\"}},\"required\":[\"path\",\"new_name\"]}",
            ToolTier.ACT, writes));
        var move = new FilesTool ("files.move", "Move a file into another folder. Nothing is replaced.",
            "{\"type\":\"object\",\"properties\":{\"path\":{\"type\":\"string\"},\"folder\":{\"type\":\"string\"}},\"required\":[\"path\",\"folder\"]}",
            ToolTier.ACT, writes);
        // Where a file goes is something the person must be able to see in what they asked
        move.watched = { "folder" };
        registry.add (move);
        registry.add (new FilesTool ("files.trash", "Move a file to the trash. The person can put it back.", path_schema, ToolTier.ACT, writes));
    }
}

class FilesTool : Tool {
    public override bool undoable { get { return tier == ToolTier.ACT; } }

    public FilesTool (string name, string description, string schema, ToolTier tier, string[] permissions) {
        Object (name: name, description: description, schema: schema, tier: tier, permissions: permissions);
    }

    // An absolute path with "." and ".." resolved and no trailing slash; null for anything not absolute. A path can never climb
    // out of a folder this way: it is resolved before it is compared with the folders the tool declared.
    public static string? normalize (string path) {
        if (!path.has_prefix ("/")) return null;
        var parts = new GenericArray<string> ();
        foreach (var part in path.split ("/")) {
            if (part == "" || part == ".") continue;
            if (part == "..") {
                if (parts.length > 0) parts.remove_index (parts.length - 1);
                continue;
            }
            parts.add (part);
        }
        return "/" + string.joinv ("/", parts.data);
    }

    private static string arg (Json.Object a, string key) throws ToolError {
        if (!a.has_member (key) || a.get_member (key).get_value_type () != typeof (string) || a.get_string_member (key).strip () == "") {
            throw new ToolError.BAD_ARGUMENTS ("%s is missing".printf (key));
        }
        return a.get_string_member (key);
    }

    // The path of an argument, resolved, and the provider that stands for the permission the tool declared for it
    private FilesProvider provider (ToolContext ctx, string path, bool write) throws Error {
        return (FilesProvider) ctx.capability ((write ? "files.write:" : "files:") + path);
    }

    private string clean_path (Json.Object args, string key) throws ToolError {
        var p = normalize (arg (args, key));
        if (p == null) throw new ToolError.BAD_ARGUMENTS ("%s must be a full path, starting with /".printf (key));
        return p;
    }

    public override async ToolResult execute (ToolContext ctx, Json.Object args) throws Error {
        switch (name) {
            case "files.list":
                var folder = clean_path (args, "folder");
                return new ToolResult (yield provider (ctx, folder, false).list (folder));
            case "files.read":
                var path = clean_path (args, "path");
                return new ToolResult (yield provider (ctx, path, false).read (path, ADAPTER_MAX_CHARS));
            case "files.rename":
                var path = clean_path (args, "path");
                var new_name = arg (args, "new_name");
                if (new_name.contains ("/") || new_name == "." || new_name == "..") {
                    throw new ToolError.BAD_ARGUMENTS ("new_name is a name, not a path");
                }
                var moved = yield provider (ctx, path, true).rename (path, new_name);
                return done (path, moved, "Renamed to %s.".printf (Path.get_basename (moved)));
            case "files.move":
                var path = clean_path (args, "path");
                var folder = clean_path (args, "folder");
                // Both ends must be inside what the tool declared
                provider (ctx, folder, true);
                var moved = yield provider (ctx, path, true).move (path, folder);
                return done (path, moved, "Moved to %s.".printf (folder));
            default:
                var path = clean_path (args, "path");
                yield provider (ctx, path, true).trash (path);
                return done (path, "", "Moved %s to the trash.".printf (Path.get_basename (path)));
        }
    }

    private static ToolResult done (string before, string after, string text) {
        var r = new ToolResult (text);
        r.undo_data = new Variant ("(ss)", before, after);
        r.summary = text;
        return r;
    }

    public override async void undo (ToolContext ctx, Json.Object args, ToolResult result) throws Error {
        if (result.undo_data == null) throw new ToolError.FAILED ("It cannot be taken back.");
        string before, after;
        result.undo_data.get ("(ss)", out before, out after);
        var files = provider (ctx, before, true);
        switch (name) {
            case "files.rename":
                yield files.rename (after, Path.get_basename (before));
                break;
            case "files.move":
                yield files.move (after, Path.get_dirname (before));
                break;
            default:
                yield files.restore (before);
                break;
        }
    }

    public override string describe (Json.Object args) {
        string path = args.has_member ("path") && args.get_member ("path").get_value_type () == typeof (string) ? Path.get_basename (args.get_string_member ("path")) : "";
        switch (name) {
            case "files.list": return _("Look at the files in %s").printf (args.has_member ("folder") ? args.get_string_member ("folder") : "");
            case "files.read": return _("Read %s").printf (path);
            case "files.rename": return _("Rename %s to %s").printf (path, args.has_member ("new_name") ? args.get_string_member ("new_name") : "");
            case "files.move": return _("Move %s to %s").printf (path, args.has_member ("folder") ? args.get_string_member ("folder") : "");
            default: return _("Move %s to the trash").printf (path);
        }
    }
}

// The files pack over GIO. Links are followed before anything is compared with the granted folders, so a link inside a folder
// cannot lead out of it. Trash is g_file_trash; the undo finds the item in trash:/// by the path it came from.
public class GioFiles : Object, FilesProvider {
    public string[] folders { get; construct; }

    public GioFiles (string[] folders) {
        Object (folders: folders);
    }

    private bool inside (string path) {
        foreach (var f in folders) {
            var norm = FilesTool.normalize (f);
            if (norm != null && (path == norm || path.has_prefix (norm + "/"))) return true;
        }
        return false;
    }

    // The real path, links resolved, which must lie in a granted folder. A file that does not exist yet is judged by its folder.
    private string checked (string path, bool must_exist = true) throws Error {
        var real = Posix.realpath (path);
        if (real == null) {
            if (must_exist) throw new IOError.NOT_FOUND ("%s is not there.", path);
            var parent = Posix.realpath (Path.get_dirname (path));
            if (parent == null) throw new IOError.NOT_FOUND ("%s is not there.", Path.get_dirname (path));
            real = Path.build_filename (parent, Path.get_basename (path));
        }
        // The granted folders may themselves be reached through a link (/home on an atomic system): compare by real path too
        if (!inside (real)) {
            bool ok = false;
            foreach (var f in folders) {
                var rf = Posix.realpath (f);
                if (rf != null && (real == rf || real.has_prefix (rf + "/"))) ok = true;
            }
            if (!ok) throw new IOError.PERMISSION_DENIED ("%s is outside the folders you shared.", path);
        }
        return real;
    }

    public async string list (string folder) throws Error {
        var dir = File.new_for_path (checked (folder));
        var en = yield dir.enumerate_children_async ("standard::name,standard::type,standard::size,standard::is-hidden", FileQueryInfoFlags.NOFOLLOW_SYMLINKS, Priority.DEFAULT);
        var dirs = new GenericArray<string> ();
        var files = new GenericArray<string> ();
        while (true) {
            var batch = yield en.next_files_async (64, Priority.DEFAULT);
            if (batch == null) break;
            foreach (var info in batch) {
                if (info.get_is_hidden ()) continue;
                if (info.get_file_type () == FileType.DIRECTORY) {
                    dirs.add (info.get_name () + "/");
                } else {
                    files.add ("%s (%s)".printf (info.get_name (), format_size (info.get_size ())));
                }
            }
            if (dirs.length + files.length > 300) break;
        }
        dirs.sort (strcmp);
        files.sort (strcmp);
        var lines = new GenericArray<string> ();
        for (int i = 0; i < dirs.length; i++) lines.add (dirs[i]);
        for (int i = 0; i < files.length; i++) lines.add (files[i]);
        return lines.length == 0 ? "The folder is empty." : string.joinv ("\n", lines.data);
    }

    public async string read (string path, int max_chars) throws Error {
        var file = File.new_for_path (checked (path));
        var info = yield file.query_info_async ("standard::content-type,standard::size,standard::type", FileQueryInfoFlags.NONE, Priority.DEFAULT);
        if (info.get_file_type () != FileType.REGULAR) throw new IOError.NOT_REGULAR_FILE ("That is not a file.");
        var type = info.get_content_type () ?? "";
        if (!ContentType.is_a (type, "text/plain") && !type.has_suffix ("+xml") && !type.has_suffix ("json") && !type.has_suffix ("xml")) {
            throw new IOError.NOT_SUPPORTED ("That file is not text.");
        }
        var stream = yield file.read_async (Priority.DEFAULT);
        var buffer = new uint8[max_chars * 4 + 1];
        var got = yield stream.read_async (buffer[0:max_chars * 4], Priority.DEFAULT);
        yield stream.close_async (Priority.DEFAULT);
        var text = ((string) buffer[0:got]).make_valid ();
        return TerminalText.limit (text, max_chars, false);
    }

    public async string rename (string path, string new_name) throws Error {
        var real = checked (path);
        var target = Path.build_filename (Path.get_dirname (real), new_name);
        if (FileUtils.test (target, FileTest.EXISTS)) throw new IOError.EXISTS ("%s already exists.", new_name);
        yield File.new_for_path (real).move_async (File.new_for_path (target), FileCopyFlags.NOFOLLOW_SYMLINKS, Priority.DEFAULT, null, null);
        return target;
    }

    public async string move (string path, string folder) throws Error {
        var real = checked (path);
        var dest = checked (folder);
        if (!FileUtils.test (dest, FileTest.IS_DIR)) throw new IOError.NOT_DIRECTORY ("%s is not a folder.", folder);
        var target = Path.build_filename (dest, Path.get_basename (real));
        if (FileUtils.test (target, FileTest.EXISTS)) throw new IOError.EXISTS ("%s already has a file called %s.", folder, Path.get_basename (real));
        yield File.new_for_path (real).move_async (File.new_for_path (target), FileCopyFlags.NOFOLLOW_SYMLINKS, Priority.DEFAULT, null, null);
        return target;
    }

    public async void trash (string path) throws Error {
        yield File.new_for_path (checked (path)).trash_async (Priority.DEFAULT);
    }

    public async void restore (string original_path) throws Error {
        var want = checked (original_path, false);
        var bin = File.new_for_uri ("trash:///");
        var en = yield bin.enumerate_children_async ("standard::name,trash::orig-path,trash::deletion-date", FileQueryInfoFlags.NONE, Priority.DEFAULT);
        string? best = null;
        string best_date = "";
        while (true) {
            var batch = yield en.next_files_async (64, Priority.DEFAULT);
            if (batch == null) break;
            foreach (var info in batch) {
                var orig = info.get_attribute_byte_string ("trash::orig-path");
                if (orig != want && orig != original_path) continue;
                var date = info.get_attribute_string ("trash::deletion-date") ?? "";
                if (best == null || date > best_date) {
                    best = info.get_name ();
                    best_date = date;
                }
            }
        }
        if (best == null) throw new IOError.NOT_FOUND ("It is no longer in the trash.");
        if (FileUtils.test (want, FileTest.EXISTS)) throw new IOError.EXISTS ("Something else is at %s now.", original_path);
        yield bin.get_child (best).move_async (File.new_for_path (want), FileCopyFlags.NOFOLLOW_SYMLINKS, Priority.DEFAULT, null, null);
    }
}

}
