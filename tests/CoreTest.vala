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

        // The completion model is the "completion" one, never picked by Ask
        var coder = yield client.find_completion_model ();
        check (coder.id == "coder" && coder.fim_middle == "<M>", "completion model was " + coder.id);
        var filled = yield client.complete (coder, "before", "after", 16);
        check (filled == "<P>before<S>after<M>|<P>,<S>,<M>|16", "completion was '" + filled + "'");

        // The service says whether the model ran out of tokens (16 does in the stand-in), so a half line can be dropped
        bool cut;
        yield client.complete_marked (coder, "a", "b", 16, null, out cut);
        check (cut, "a completion that ran out of tokens was not marked");
        yield client.complete_marked (coder, "a", "b", 17, null, out cut);
        check (!cut, "a finished completion was marked as cut");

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
    // The service says AI is on, so nothing hides; one that is not running does not count as off
    check (!(yield client.is_turned_off ()), "AI reported off");
    check (!(yield no_service.is_turned_off ()), "a missing service counted as off");
    // With AI turned off the service says so, and nothing else is answered
    var off = new Marble.ModelsClient (Environment.get_variable ("MODELS_OFF_SOCKET"));
    check (yield off.is_turned_off (), "AI off was not reported");
    try {
        yield off.find_chat_model ();
        check (false, "a model was offered while AI is off");
    } catch (Marble.ModelsError.DISABLED e) {
    } catch (Error e) {
        check (false, "wrong error while AI is off: " + e.message);
    }
    // The gate follows the service: available when it is on, and not when it says off. A service that cannot be reached counts as
    // unavailable, so nothing shows
    var gate = new Marble.AiGate (client);
    var gate_off = new Marble.AiGate (off);
    var gate_none = new Marble.AiGate (no_service);
    check (!gate.available && !gate_off.available, "the gate was open before it knew");
    Timeout.add (2500, () => {
        check (gate.available, "the gate is closed while AI is on");
        check (!gate_off.available, "the gate is open while AI is off");
        check (!gate_none.available, "the gate is open when the service cannot be reached");
        loop.quit ();
        return Source.REMOVE;
    });
}

int main () {
    var loop = new MainLoop ();
    run_tests.begin (loop);
    loop.run ();
    if (failures == 0) print ("OK\n");
    return failures == 0 ? 0 : 1;
}
