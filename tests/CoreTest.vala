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

        // The options for a short background answer are sent only when asked for
        check ((yield client.ask (model, null, "options", null)) == "echo:{\"chat_template_kwargs\": null, \"max_tokens\": null}",
               "options were sent unasked");
        client.thinking = false;
        client.max_tokens = 300;
        check ((yield client.ask (model, null, "options", null))
               == "echo:{\"chat_template_kwargs\": {\"enable_thinking\": false}, \"max_tokens\": 300}",
               "thinking was not turned off");
        client.thinking = true;
        client.max_tokens = 0;

        // For background work: the model on the neural processor, unless the person picked another that is still installed
        var local = yield client.list_local_chat_models ();
        check (local.length == 1 && local[0].id == "tiny" && local[0].device == "npu", "local chat models were wrong");
        check ((yield client.find_summary_model ("gone")).id == "tiny", "a removed choice did not fall back");

        // For work where quality matters: the highest ranked model that fits, then the one that reads the most
        var ranked = new Marble.ModelsClient (Environment.get_variable ("MODELS_RANKED_SOCKET"));
        var best = yield ranked.find_best_chat_model ();
        check (best.id == "wide" && best.rank == 20 && best.context == 32768, "the best model was " + best.id);

        // An answer of a given shape, in one piece
        var schema = new Json.Object ();
        schema.set_string_member ("type", "object");
        var answer = yield client.ask_json (model, "Be brief.", "shape this", schema);
        check (answer.get_string_member ("text") == "shape this" && !answer.get_boolean_member ("stream")
               && answer.get_object_member ("schema").get_string_member ("type") == "object", "the request for JSON was wrong");
        foreach (var bad in new string[] { "not json", "a list", "cut" }) {
            try {
                yield client.ask_json (model, null, bad, schema);
                check (false, "a bad answer was accepted: " + bad);
            } catch (Marble.ModelsError.FAILED e) {
            }
        }

        // A model outside this computer: the service wants to know who asks and that the person agreed, and refuses private
        // content; its words (which name the provider) reach the caller
        var cloud = new Marble.ChatModel ("claude:model", "Claude", "chat");
        cloud.origin = "cloud:anthropic";
        client.app_id = "org.example.App";
        try {
            yield client.ask (cloud, null, "hi", null);
            check (false, "a cloud model answered without the person's agreement");
        } catch (Marble.ModelsError.FAILED e) {
            check (e.message.contains ("Anthropic"), "the refusal did not name the provider: " + e.message);
        }
        client.consent_given = true;
        check ((yield client.ask (cloud, null, "hi", null)) == "echo:hi", "the agreed cloud request did not go through");
        client.private_content = true;
        try {
            yield client.ask (cloud, null, "hi", null);
            check (false, "private content went to a cloud model");
        } catch (Marble.ModelsError.FAILED e) {
            check (e.message.contains ("private"), "the private refusal said: " + e.message);
        }
        client.private_content = false;
        client.app_id = "";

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

        // The list for the model switcher: chat and coding models only, each with where it runs
        var list = yield client.list_models ();
        check (list.length == 2, "the list had %u models".printf (list.length));
        check (list[0].id == "tiny" && list[0].device == "npu" && !list[0].tools && list[0].is_local, "first entry was " + list[0].id);
        check (list[1].id == "mid" && list[1].device == "gpu" && list[1].tools && list[1].provider == "oculus", "second entry was " + list[1].id);

        // What the person chose for an app: a model, how cloud models are treated, and what they agreed to for good
        var prefs_path = Path.build_filename (DirUtils.make_tmp ("marble-prefs-XXXXXX"), "prefs.ini");
        var prefs = new Marble.ModelPrefs ("org.example.App", prefs_path);
        check (prefs.chosen_model () == null, "a model was chosen before the person picked one");
        check (prefs.cloud_policy () == Marble.CloudPolicy.ASK, "the default policy is not Ask each time");
        prefs.choose_model ("mid");
        check (new Marble.ModelPrefs ("org.example.App", prefs_path).chosen_model () == "mid", "the choice was not kept");
        check (new Marble.ModelPrefs ("org.example.Other", prefs_path).chosen_model () == null, "a choice leaked to another app");
        var away = new Marble.ChatModel ("c", "Claude", "chat");
        away.origin = "cloud:anthropic";
        check (prefs.allows (list[0]) && !prefs.needs_consent (list[0]), "a model on this computer needs consent");
        check (prefs.allows (away) && prefs.needs_consent (away), "a cloud model did not ask first");
        prefs.remember_consent ("cloud:anthropic");
        check (!prefs.needs_consent (away), "a remembered agreement was asked again");
        prefs.set_cloud_policy (Marble.CloudPolicy.NEVER);
        check (!prefs.allows (away) && prefs.allows (list[1]), "Never did not keep a cloud model out, or blocked a local one");
        FileUtils.unlink (prefs_path);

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
        install_tests.begin (loop);
        return Source.REMOVE;
    });
}

// An install that is already running (the stand-in moves it on at each look) is found, followed with its progress, and ends
// as installed; a request for a model that is installing is INSTALLING, not NO_MODEL; with no install listed, nothing attaches
async void install_tests (MainLoop loop) {
    var path = Environment.get_variable ("MODELS_INSTALL_SOCKET");
    var client = new Marble.ModelsClient (path);
    var watch = new Marble.InstallWatch (client, "ace");
    var seen = new GenericArray<int> ();
    bool installed = false;
    string? error = null;
    bool over = false;
    watch.changed.connect (() => {
        if (watch.status != null && watch.status.state == "downloading") seen.add ((int) (watch.status.fraction * 100));
    });
    watch.finished.connect ((ok, why) => {
        installed = ok;
        error = why;
        over = true;
    });
    check ((yield watch.attach ()), "did not attach to the running install");
    check (watch.status != null && watch.status.name == "Music model", "the name was not read");
    check (watch.status != null && watch.status.describe ().contains ("of"), "no progress words: " + (watch.status != null ? watch.status.describe () : "null"));
    yield wait_over (() => over);
    check (over && installed && error == "", "the install did not end as installed: %s".printf (error ?? "no end"));
    check (seen.length >= 1, "no downloading progress was seen");
    check (!watch.watching, "still watching after the end");

    try {
        yield client.generate_media ("music/generate", new Json.Object ());
        check (false, "an install in progress answered as if it were done");
    } catch (Marble.ModelsError.INSTALLING e) {
        // right
    } catch (Error e) {
        check (false, "wrong error for a model that is installing: " + e.message);
    }

    // Nothing running: nothing to attach to
    var quiet = new Marble.InstallWatch (new Marble.ModelsClient (Environment.get_variable ("MODELS_SOCKET")), "ace");
    check (!(yield quiet.attach ()), "attached to an install that is not running");
    // A service that is not there does not end a watch: it only says so
    var gone = new Marble.InstallWatch (new Marble.ModelsClient ("/nonexistent/api.sock"), "ace");
    check (!(yield gone.attach ()), "attached with no service");
    loop.quit ();
}

delegate bool Done ();

async void wait_over (Done done) {
    var deadline = get_monotonic_time () + 15 * 1000000;
    while (!done () && get_monotonic_time () < deadline) {
        Timeout.add (100, wait_over.callback);
        yield;
    }
}

int main () {
    var loop = new MainLoop ();
    run_tests.begin (loop);
    loop.run ();
    if (failures == 0) print ("OK\n");
    return failures == 0 ? 0 : 1;
}
