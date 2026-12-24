// A settings provider for the Ask examples: two settings, one of which the system must authorize
public class ExampleSettings : Object, Marble.SettingsProvider, Marble.Authorizer {
    private HashTable<string, string> values = new HashTable<string, string> (str_hash, str_equal);
    private Marble.SettingEntry[] list;

    public Marble.Authorizer? authorizer { get { return this; } }

    public ExampleSettings () {
        var brightness = new Marble.SettingEntry ("display.brightness", "Screen brightness", "number", "How bright the screen is");
        brightness.min = 5;
        brightness.max = 100;
        var firewall = new Marble.SettingEntry ("security.firewall", "Firewall", "bool", "Blocks connections from outside") { privileged = true };
        list = { brightness, firewall };
        values["display.brightness"] = "80";
        values["security.firewall"] = "on";
    }

    public Marble.SettingEntry[] entries () { return list; }
    public async string read_value (string id) throws Error { return values[id]; }
    public async void write_value (string id, string value) throws Error {
        values[id] = value;
        print ("setting %s = %s\n", id, value);
    }
    public async bool authorize (string id, string message) throws Error {
        print ("authorize: %s\n", message);
        return true;
    }
}
