#pragma once

// Buffering gate: one shared 'should audio and video wait together' decision.
//
// Background (field report 2026-11-01): Bilibili's audio track is a separate CDN request, while video goes through the demux session.
// When the audio connection drops, the demux-side queue stays full, so video keeps running and the sound is gone --
// the user sees 'stuck + muted', and the log only shows the audio side's own underrun count.
// The video side already has Phase::Buffering; the audio side had no matching signal. This class adds that missing half.
//
// Pure logic, no threads, no network, no clock: each engine tick feeds in both levels and a millisecond timestamp,
// and it answers 'should we hold now', and when held too long, says 'reconnect' or 'give up'.
// Pure logic: no threads, no network, no clock of its own. The engine feeds the two
// water levels and a millisecond timestamp once per loop turn; the gate answers
// "should we hold now", and - when the hold lasts too long - "reconnect" or "give up".
namespace lumivo::engine {

struct BufferingGateLimits {
    // Audio level (ms). Dropping below enter starts holding; it ends only after getting back to exit. Without this hysteresis
    // it toggles several times a second near the threshold and the sound stutters.
    //
    // exit must be clearly below the **steady-state** level, or it never releases: the PCM ring holds about 1 second,
    // and in steady state jitters between 987 and 1019, so putting exit at 1000 means 'always just short'.
    // Field report 2026-11-01: pcmMs=0 at open triggered a hold, then PCM settled at 987 -> gate stuck
    // for 5 seconds -> false reconnect -> sound gone for good, and 'resume last playback' looked broken.
    // The exit thresholds must sit well below the *steady* level. The PCM ring holds
    // about one second and idles at 987..1019 ms, so an exit of 1000 never clears.
    double enterPcmMs = 300.0;
    double enterQueuedMs = 500.0;
    double exitPcmMs = 500.0;
    double exitQueuedMs = 1500.0;
    // Grace period after open: PCM is still 0 here (just opened, not yet prefilled),
    // so the level is not judged. Without it every playback start would be judged 'audio dried up'.
    // Grace period after opening: the PCM ring is still empty, so no water level is
    // judged. Without it every playback starts by declaring the sound dry.
    long long warmupMs = 2000;
    // Held this long without recovering: the connection is broken, not just slow.
    long long reconnectAfterMs = 5000;
    // How many reconnects one playback may use; once used up, give up and hand the choice back to the user.
    int reconnectBudget = 2;
};

class BufferingGate {
public:
    enum class Action { None, Reconnect, GiveUp };

    explicit BufferingGate(BufferingGateLimits limits = BufferingGateLimits{}) : limits_(limits) {}

    // Call once per tick. With audioAvailable=false (local file without audio, or the audio track was turned off) only the video side counts,
    // and the gate itself stays 'not holding'.
    Action update(bool audioAvailable, double pcmMs, double queuedMs, long long nowMs) {
        // The first call records the start; within the grace period never hold: a 0 now means 'not filled yet', not 'broken'.
        // The first call records the start; nothing is held during the grace period,
        // because a zero here means "not filled yet", not "run dry".
        if (!armed_) {
            armed_ = true;
            armedAtMs_ = nowMs;
            holding_ = false;
            gaveUp_ = false;
            sinceMs_ = nowMs;
        }
        if (nowMs - armedAtMs_ < limits_.warmupMs) {
            holding_ = false;
            return Action::None;
        }
        if (!audioAvailable) {
            holding_ = false;
            gaveUp_ = false;
            sinceMs_ = nowMs;
            return Action::None;
        }
        const bool low = holding_ ? (pcmMs < limits_.exitPcmMs || queuedMs < limits_.exitQueuedMs)
                                  : (pcmMs < limits_.enterPcmMs || queuedMs < limits_.enterQueuedMs);
        if (low && !holding_) {
            holding_ = true;
            sinceMs_ = nowMs;
            gaveUp_ = false;
        } else if (!low && holding_) {
            holding_ = false;
            gaveUp_ = false;
        }
        if (!holding_ || gaveUp_) return Action::None;
        if (nowMs - sinceMs_ < limits_.reconnectAfterMs) return Action::None;
        if (reconnects_ < limits_.reconnectBudget) {
            ++reconnects_;
            sinceMs_ = nowMs;   // give the reconnect a fresh waiting window
            return Action::Reconnect;
        }
        gaveUp_ = true;
        return Action::GiveUp;
    }

    // Call when the reconnect also failed: releases the hold and keeps 'gave up', so after the engine tells the user once, video can continue
    // (muted). Only the hold is cleared, not the give-up, so the gate does not go back to the start of another round.
    // Called when reopening failed as well: release the hold but keep "gave up", so the
    // engine can tell the user once and the picture is not frozen for good.
    void abandon() { holding_ = false; gaveUp_ = true; }

    // Call after a seek or audio track change: buffers are cleared then refilled, and that should not count as 'broken'.
    // Only resets the grace period and hold state, **not** the reconnect count -- otherwise one outage could reconnect forever.
    // Called after a seek or a track change: the buffer empties before it refills and
    // that stretch must not read as a dead stream. The reconnect count is kept, so a
    // broken stream cannot buy itself an unlimited number of reconnects.
    void rearm(long long nowMs) {
        armed_ = true;
        armedAtMs_ = nowMs;
        holding_ = false;
        gaveUp_ = false;
        sinceMs_ = nowMs;
    }

    bool holding() const { return holding_; }
    bool gaveUp() const { return gaveUp_; }
    int reconnects() const { return reconnects_; }
    const BufferingGateLimits& limits() const { return limits_; }

private:
    BufferingGateLimits limits_{};
    bool armed_ = false;
    bool holding_ = false;
    bool gaveUp_ = false;
    int reconnects_ = 0;
    long long armedAtMs_ = 0;
    long long sinceMs_ = 0;
};

}  // namespace lumivo::engine
