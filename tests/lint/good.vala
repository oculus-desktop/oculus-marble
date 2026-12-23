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
