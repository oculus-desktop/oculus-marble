// Talks to a stand-in model service (tests/fake-service.py) on the socket named by MODELS_SOCKET.
int failures = 0;

void check (bool ok, string what) {
    if (!ok) {
        stderr.printf ("FAIL: %s\n", what);
        failures++;
    }
}

async void run_tests (MainLoop loop) {
    var client = new Marble.ModelsClient (Environment.get_variable ("MODELS_SOCKET"));
    var no_service = new Marble.ModelsClient ("/nonexistent/api.sock");
    try {
        // The first chat or coding model that is installed, not the music model that comes first
        var model = yield client.find_chat_model ();
        check (model.id == "tiny" && model.kind == "chat", "picked " + model.id);

        var pieces = new GenericArray<string> ();
        var whole = yield client.ask (model, "Be brief.", "say hello", (p) => pieces.add (p));
        check (whole == "echo:say hello", "answer was '" + whole + "'");
        check (pieces.length >= 2, "the answer did not arrive in pieces (%u)".printf (pieces.length));

        // Cancelling stops the answer
        var cancel = new Cancellable ();
        try {
            yield client.ask (model, null, "slow", (p) => cancel.cancel (), cancel);
            check (false, "a cancelled answer finished");
        } catch (IOError.CANCELLED e) {
        }
    } catch (Error e) {
        check (false, "service calls: " + e.message);
    }
    try {
        yield no_service.find_chat_model ();
        check (false, "no service was not reported");
    } catch (Marble.ModelsError.UNAVAILABLE e) {
    } catch (Error e) {
        check (false, "wrong error for no service: " + e.message);
    }
    loop.quit ();
}

int main () {
    var loop = new MainLoop ();
    run_tests.begin (loop);
    loop.run ();
    if (failures == 0) print ("OK\n");
    return failures == 0 ? 0 : 1;
}
