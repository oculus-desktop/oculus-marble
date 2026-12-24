void setup (Marble.AskPanel panel, Marble.ToolRegistry registry, Marble.ModelsClient client, Marble.ChatModel model) throws Error {
    panel.accepted.connect ((text) => put_formula (text));
    var p = new Marble.AskPanel () { accept_label = "Replace" };
    registry.add (new Marble.FuncTool ("x.y", "no tier", "{}", 0, null, (ctx, args) => new Marble.ToolResult ("ok")));
    client.ask.begin (model, null, "hi", null);
}
class Sneaky : Marble.Tool {
    public Sneaky () { Object (name: "a.b", description: "d", schema: "{}"); }
}
async void runs_itself (Marble.Tool tool, Marble.ToolContext ctx, Json.Object args) throws Error {
    yield tool.execute (ctx, args);
}
