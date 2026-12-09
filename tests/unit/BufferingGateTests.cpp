#include "lumivo/engine/BufferingGate.h"

#include <cstdio>

using lumivo::engine::BufferingGate;

namespace {
int failures = 0;
void check(bool ok, const char* what) {
    std::printf("%s %s\n", ok ? "PASS" : "FAIL", what);
    if (!ok) ++failures;
}
}  // namespace

namespace {
// The unit tests only cover the level and timeout decisions; the grace period is tested separately.
BufferingGate makeGate() {
    lumivo::engine::BufferingGateLimits limits;
    limits.warmupMs = 0;
    return BufferingGate(limits);
}
}  // namespace

int main() {
    // Just opened, PCM still 0: no level decision inside the grace period (the 2026-11-01 field misfire was here).
    {
        BufferingGate g;   // default 2000 ms grace
        check(g.update(true, 0.0, 0.0, 0) == BufferingGate::Action::None, "warm-up: an empty ring right after open is not dryness");
        check(!g.holding(), "warm-up: nothing is held while the ring fills");
        g.update(true, 0.0, 0.0, 1999);
        check(!g.holding(), "warm-up: still filling one millisecond before the grace period ends");
        g.update(true, 0.0, 0.0, 2100);
        check(g.holding(), "warm-up: past the grace period a dry ring does hold");
    }
    // The PCM ring settles at about 1 s (measured 987...1019): the exit threshold must be below it, or it never releases.
    {
        BufferingGate g = makeGate();
        g.update(true, 100.0, 100.0, 0);
        check(g.holding(), "a dry start holds");
        g.update(true, 987.0, 2517.0, 100);
        check(!g.holding(), "the steady PCM level (987 ms) releases the hold");
    }
    // Steady state does not hold.
    {
        auto g = makeGate();
        check(g.update(true, 1000.0, 2517.0, 0) == BufferingGate::Action::None, "steady levels never ask for an action");
        check(!g.holding(), "steady levels do not hold");
    }
    // Dropping below the enter threshold holds, but it is not yet time to reconnect.
    {
        auto g = makeGate();
        check(g.update(true, 250.0, 400.0, 1000) == BufferingGate::Action::None, "entering the hold is not an action");
        check(g.holding(), "below the enter thresholds the gate holds");
    }
    // Hysteresis: back between enter and exit still holds.
    {
        auto g = makeGate();
        g.update(true, 250.0, 400.0, 0);
        g.update(true, 800.0, 1200.0, 1000);
        check(g.holding(), "a partial recovery between enter and exit keeps holding");
    }
    // Released only when both paths are back above exit.
    {
        auto g = makeGate();
        g.update(true, 250.0, 400.0, 0);
        g.update(true, 1100.0, 1600.0, 1000);
        check(!g.holding(), "reaching both exit thresholds releases the hold");
    }
    // One low path also holds: read-ahead queue broken, a little PCM left.
    {
        auto g = makeGate();
        g.update(true, 900.0, 100.0, 0);
        check(g.holding(), "a dry read-ahead queue alone is enough to hold");
    }
    // 5-second window, reconnect budget, give up.
    {
        auto g = makeGate();
        g.update(true, 100.0, 100.0, 0);
        check(g.update(true, 100.0, 100.0, 4999) == BufferingGate::Action::None, "nothing happens before 5 s");
        check(g.update(true, 100.0, 100.0, 5000) == BufferingGate::Action::Reconnect, "5 s of dryness asks for a reconnect");
        check(g.reconnects() == 1, "the reconnect is counted");
        check(g.update(true, 100.0, 100.0, 9000) == BufferingGate::Action::None, "a reconnect restarts the 5 s window");
        check(g.update(true, 100.0, 100.0, 10000) == BufferingGate::Action::Reconnect, "the budget allows a second reconnect");
        check(g.update(true, 100.0, 100.0, 15000) == BufferingGate::Action::GiveUp, "a spent budget gives up");
        check(g.gaveUp(), "giving up is sticky");
        check(g.update(true, 100.0, 100.0, 60000) == BufferingGate::Action::None, "a given-up gate stops asking");
    }
    // Data returns after a reconnect: hold released, reconnect count kept.
    {
        auto g = makeGate();
        g.update(true, 100.0, 100.0, 0);
        g.update(true, 100.0, 100.0, 5000);
        check(g.update(true, 1100.0, 1600.0, 6000) == BufferingGate::Action::None, "recovery after a reconnect is silent");
        check(!g.holding() && !g.gaveUp(), "recovery clears both hold and give-up");
        check(g.reconnects() == 1, "recovery keeps the reconnect count");
    }
    // Reconnect also fails: hold released, "gave up" kept -- the engine reports it once and the picture is no longer frozen.
    {
        auto g = makeGate();
        g.update(true, 100.0, 100.0, 0);
        g.update(true, 100.0, 100.0, 5000);
        g.update(true, 100.0, 100.0, 10000);
        check(g.update(true, 100.0, 100.0, 15000) == BufferingGate::Action::GiveUp, "a third dry window gives up");
        g.abandon();
        check(!g.holding() && g.gaveUp(), "abandon releases the hold but keeps giving up");
    }
    // Grace restarts after a seek or audio track change: draining and refilling is not a stall, but the reconnect count is not reset.
    {
        BufferingGate g;   // default 2000 ms grace
        g.update(true, 1000.0, 2517.0, 0);
        g.rearm(1000);
        check(g.update(true, 0.0, 0.0, 1500) == BufferingGate::Action::None, "rearm: an empty ring after a seek is not dryness");
        check(!g.holding(), "rearm: nothing is held while the ring refills");
        g.update(true, 0.0, 0.0, 3100);
        check(g.holding(), "rearm: past the grace period a dry ring holds again");
    }
    // No audio (local file with no audio track open, or the track switched off): no hold.
    {
        auto g = makeGate();
        check(g.update(false, 0.0, 0.0, 0) == BufferingGate::Action::None, "no audio means no action");
        check(!g.holding(), "no audio never holds");
    }
    // Thresholds can be changed from outside: tuned in the field for the network.
    {
        lumivo::engine::BufferingGateLimits limits;
        limits.warmupMs = 0;
        limits.enterPcmMs = 150.0;
        limits.exitPcmMs = 400.0;
        BufferingGate g(limits);
        g.update(true, 200.0, 5000.0, 0);
        check(!g.holding(), "a lowered enter threshold ignores 200 ms of PCM");
        g.update(true, 100.0, 5000.0, 1000);
        check(g.holding(), "the lowered threshold still holds at 100 ms");
    }

    if (failures) std::printf("buffering gate: %d failure(s)\n", failures);
    else std::printf("buffering gate: all checks passed\n");
    return failures ? 1 : 0;
}
