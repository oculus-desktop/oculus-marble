/*
 * SPDX-License-Identifier: LGPL-2.1-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop
 */

namespace Marble {

// A single-use permission for one call, given because a person clicked or pressed a key. Only HumanGate makes them.
public class Ticket : Object {
    public string call_id { get; construct; }
    public int64 expires { get; construct; }
    public bool used { get; set; default = false; }

    internal Ticket (string call_id, int64 expires) {
        Object (call_id: call_id, expires: expires);
    }
}

// Lets the final step of an action run only from a real click or key press. The widgets call grant () from their input
// handlers (and from nowhere else); a card's Accept needs the ticket, so a model's output, a timer or a script cannot press it.
public class HumanGate : Object {
    // A click is turned into a call within this long
    public const int64 LIFETIME_US = 5 * TimeSpan.SECOND;

    private int64 clock_offset = 0;

    // Tests move the clock without waiting
    public void advance (int64 us) {
        clock_offset += us;
    }

    private int64 now () {
        return get_monotonic_time () + clock_offset;
    }

    public Ticket grant (string call_id) {
        return new Ticket (call_id, now () + LIFETIME_US);
    }

    // True once for a ticket that is for this call and has not run out
    public bool redeem (Ticket? ticket, string call_id) {
        if (ticket == null || ticket.used || ticket.call_id != call_id || now () > ticket.expires) return false;
        ticket.used = true;
        return true;
    }
}

}
