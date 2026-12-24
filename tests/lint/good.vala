// An app that registers its own tool the way it should, and asks through the panel
void setup (Marble.AskPanel panel, Marble.ToolRegistry registry) throws Error {
    panel.use_tools (registry, "com.example.App", "document.replace_selection");
    registry.add (new Marble.FuncTool ("cell.put_formula", "Put a formula", "{}", Marble.ToolTier.DRAFT, { "document.write" },
        (ctx, args) => new Marble.ToolResult ("ok")));
    // a comment may say accepted.connect or accept_label without harm
}
async string complete (Marble.ModelsClient c, Marble.CompletionModel m) throws Error {
    return yield c.complete (m, "a", "b");
}
// A tool of the app's own: it defines execute, it never calls it
class Ping : Marble.Tool {
    public Ping () { Object (name: "app.ping", description: "Ping", schema: "{}", tier: Marble.ToolTier.READ, permissions: { "app.read" }); }
    public override async Marble.ToolResult execute (Marble.ToolContext ctx, Json.Object args) throws Error {
        return new Marble.ToolResult ("pong");
    }
}
