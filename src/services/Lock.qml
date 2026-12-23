pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pam
import qs.src.core

// The lock screen's state and its password check. LockScreen.qml draws it.
//
// A lock goes through four phases and back to none:
//
//   cover   the wallpaper fades in over the windows, as the desktop frames it
//   locked  the session is locked; the glass is up and the picture follows
//           the pointer
//   leave   the password was right: the glass goes and the picture glides
//           back to the desktop's framing, still locked
//   reveal  unlocked; the wallpaper fades out from over the windows
//
// So the windows are only ever faded into the wallpaper and back, never cut.
// The session is locked for `locked` and `leave` (`held`).
//
// Kept across a reload, which rebuilds this singleton: a fresh "" would
// unlock a locked session, as the new WlSessionLock takes over the old one.
Singleton {
    id: root

    readonly property string phase: kept.phase
    readonly property bool active: kept.phase !== ""
    readonly property bool held: kept.phase === "locked" || kept.phase === "leave"

    // Asked to lock and not yet let go, as the runtime file `locked` keeps it
    // for the next bar: one that crashed or was killed under a held lock comes
    // back locked. Hyprland holds the session meanwhile behind its "lockscreen
    // app died" screen and lets a new lock take over (hypr/dewdrop.lua turns
    // on misc:allow_session_lock_restore). The wrapper that starts the bar
    // there reads it too, to start a bar that died while locked again.
    readonly property bool guarded: kept.phase !== "" && kept.phase !== "reveal"
    onGuardedChanged: lockFlag.setText(root.guarded ? "locked\n" : "")

    Component.onCompleted: {
        if (kept.phase === "" && lockFlag.text().trim() === "locked")
            kept.phase = "locked";
        LockTrace.note("lock service up, phase '" + kept.phase + "'");
    }
    onPhaseChanged: LockTrace.note("phase '" + root.phase + "'")

    // What has been typed. Never leaves this file but into PAM.
    property string password: ""
    // PAM's own words, from faillock ("The account is locked...") or a
    // failure to run at all.
    property string message: ""
    // Whether Caps Lock is on, as LockScreen.qml reads it off the keys.
    property bool capsLock: false
    // Whether Shift is held, likewise.
    property bool shift: false
    // The password was wrong: the field shakes.
    signal rejected
    // The password was right: PIN Mode's line turns green as the lock lifts.
    signal accepted

    // A check under way; the field waits on it and takes no keys.
    readonly property bool checking: pam.active
    // The last thing PAM said during this check that was not a prompt.
    // Lockouts (faillock's "The account is locked...") come as information,
    // not as an error.
    property string notice: ""
    property string attempt: ""
    property bool answered: false
    property bool automatic: false

    // PIN Mode checks the password the moment it is as long as the length
    // set for it, once, as if Return had been pressed: so through the
    // system's stack like any other try, faillock and all. A miss leaves it
    // to Return until the next lock, so a length that no longer fits (a
    // changed password) cannot keep the field from getting any longer.
    property bool missed: false
    readonly property bool automaticReady: Settings.lockAsTyped && Settings.lockPasswordLength > 0 && !root.missed

    // Off in Settings, every way of locking (the key, the menu, hypridle's
    // lock_cmd, sleep) asks this and gets nothing.
    function lock(): void {
        if (kept.phase === "" && !Settings.lockEnabled)
            return;
        if (kept.phase === "") {
            Launcher.hide();
            Preferences.hide();
            OpenPopup.dismiss();
            root.password = "";
            root.message = "";
            root.shift = false;
            root.missed = false;
            kept.phase = "cover";
        } else if (kept.phase === "leave" || kept.phase === "reveal") {
            // Asked again on the way out: back to locked. The fade under
            // way stops, and its end, if it comes, no longer matches.
            kept.phase = "locked";
        }
    }

    // LockScreen.qml reports each fade done. A cover held for sleep locks
    // only after the wake.
    function covered(): void {
        if (kept.phase === "cover" && !root.sleeping)
            kept.phase = "locked";
    }

    // --- sleep ---------------------------------------------------------------
    // Sleep from the bar covers the screen and locks as it wakes. A lock that
    // already has the keyboard when the machine goes down wakes without it:
    // the kernel switches the console for the sleep, Hyprland drops every
    // input device with it and never gives the keyboard back to the lock
    // (hyprwm/Hyprland#16178). The curtain holds the keys and clicks until
    // then, as it does while any lock comes up.
    property bool sleeping: false
    property double sleptAt: 0
    property double lastTick: 0

    function sleep(): void {
        root.lock();
        if (kept.phase === "locked") {
            // The lock screen's own Sleep: back to the cover until the wake.
            root.password = "";
            kept.phase = "cover";
        }
        root.sleeping = true;
        root.sleptAt = root.lastTick = Date.now();
        LockTrace.note("covered for sleep");
    }

    // Timers stand still while the machine sleeps, so the wake is the first
    // tick that comes late. Locks anyway once no sleep came of it.
    function sample(at: double): void {
        const late = at - root.lastTick > 2000;
        root.lastTick = at;
        if (late || at - root.sleptAt > 30000) {
            LockTrace.note(late ? "woke, locking" : "no sleep came, locking");
            root.sleeping = false;
            root.covered();
        }
    }

    Timer {
        interval: 250
        repeat: true
        running: root.sleeping
        onTriggered: root.sample(Date.now())
    }

    function left(): void {
        if (kept.phase === "leave")
            kept.phase = "reveal";
    }

    function revealed(): void {
        if (kept.phase === "reveal")
            kept.phase = "";
    }

    // LockScreen.qml reports the compositor would not lock the session, or
    // ended the lock itself: another lock screen holds it, or there is no
    // session lock at all. Nothing is locked then, so nothing may look it:
    // the curtain would stand over the windows while every key went to
    // them, a password typed at it into whatever had the focus.
    function refused(): void {
        if (!root.held)
            return;
        root.password = "";
        root.attempt = "";
        kept.phase = "";
        Notify.send("Could not lock the screen", "The compositor refused the lock. Another lock screen may be up.", ["-u", "critical"]);
    }

    // --- typing --------------------------------------------------------------
    function type(text: string): void {
        if (kept.phase !== "locked" || root.checking || !text) {
            LockTrace.note("key refused: phase '" + kept.phase + "', checking " + root.checking);
            return;
        }
        root.password += text;
        root.message = "";
        if (root.automaticReady && root.password.length === Settings.lockPasswordLength)
            root.check(true);
    }

    function erase(): void {
        if (kept.phase === "locked" && !root.checking)
            root.password = root.password.slice(0, -1);
    }

    function clear(): void {
        if (!root.checking)
            root.password = "";
    }

    function submit(): void {
        if (kept.phase === "locked" && root.password && !root.checking)
            root.check(false);
    }

    function check(automatic: bool): void {
        root.attempt = root.password;
        root.notice = "";
        root.answered = false;
        root.automatic = automatic;
        LockTrace.note("check started" + (automatic ? " (PIN Mode)" : ""));
        if (!pam.start()) {
            LockTrace.note("check could not start");
            root.message = "Could not check the password.";
        }
    }

    function finish(success: bool, trouble: string): void {
        LockTrace.note("check " + (success ? "passed" : "failed") + (trouble ? ": " + trouble : ""));
        // A miss is kept until the next lock: cleared here, the field would
        // turn back into PIN Mode's line on its way out.
        if (success && kept.phase === "locked") {
            root.attempt = "";
            root.password = "";
            root.message = "";
            kept.phase = "leave";
            root.accepted();
            return;
        }
        if (root.automatic)
            root.missed = true;
        root.attempt = "";
        root.password = "";
        root.message = trouble;
        root.rejected();
    }

    PamContext {
        id: pam

        // The system's own stack, as a login is checked.
        config: "login"

        // The password once; anything asked after it (a new password, a
        // second factor) is more than a lock screen can answer.
        onResponseRequiredChanged: {
            if (!pam.responseRequired)
                return;
            if (root.answered) {
                pam.abort();
                root.finish(false, pam.message);
                return;
            }
            root.answered = true;
            pam.respond(root.attempt);
        }
        onPamMessage: if (!pam.responseRequired && pam.message)
            root.notice = pam.message
        onCompleted: result => {
            const error = result === PamResult.Error ? "Could not check the password." : "";
            root.finish(result === PamResult.Success, pam.messageIsError ? pam.message : root.notice || error);
        }
        onError: root.finish(false, "Could not check the password.")
    }

    // A PAM module that never answers would hold `checking` and turn every
    // key away until the bar restarts.
    Timer {
        interval: 30000
        running: pam.active
        onTriggered: {
            pam.abort();
            root.finish(false, "The password check took too long.");
        }
    }

    // The curtain's fade normally ends the cover (up to 400 ms waiting on
    // the picture, then 320 ms). This locks regardless, should it never
    // finish: no screen to draw it on, or no frames drawn.
    Timer {
        running: kept.phase === "cover"
        interval: 1000
        onTriggered: root.covered()
    }

    FileView {
        id: lockFlag
        path: Paths.runtime("locked")
        blockLoading: true
        printErrors: false
    }

    PersistentProperties {
        id: kept
        reloadableId: "lock-state"

        property string phase: ""

        // Mid-fade at the reload: settle on the side that keeps it safe.
        onLoaded: {
            if (kept.phase === "cover" || kept.phase === "leave")
                kept.phase = "locked";
            else if (kept.phase === "reveal")
                kept.phase = "";
        }
    }

    // `qs ipc call lock lock`, for a keybind or hypridle's lock_cmd. There is
    // no unlock: that takes the password.
    IpcHandler {
        target: "lock"

        function lock(): void {
            root.lock();
        }

        function locked(): bool {
            return root.held;
        }
    }
}
