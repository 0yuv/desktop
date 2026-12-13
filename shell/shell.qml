import QtQuick
import Quickshell
import Quickshell.Io
import "panels"

// The shell: every menu is a panel anchored to the bars. One quickshell
// process runs them all, hidden until invoked.
//
//   qs ipc -c shell call panels toggle <name>       name: launcher power voice notifs mic clip rec
//   qs ipc -c shell call panels launcher <mode>     mode: apps (default), windows, cmd
//   qs ipc -c shell call panels close
ShellRoot {
    id: root

    // Exactly one panel is open at a time; "" means all hidden.
    property string active: ""
    property string launcherMode: "apps"

    function toggle(name) {
        root.active = (root.active === name) ? "" : name
    }

    IpcHandler {
        target: "panels"

        function toggle(name: string): void {
            root.toggle(name)
        }
        function open(name: string): void {
            root.active = name
        }
        function close(): void {
            root.active = ""
        }
        function launcher(mode: string): void {
            root.launcherMode = mode
            root.active = "launcher"
        }
    }

    Launcher {
        open: root.active === "launcher"
        mode: root.launcherMode
        onDismiss: root.active = ""
    }
    Power {
        open: root.active === "power"
        onDismiss: root.active = ""
    }
    Voice {
        open: root.active === "voice"
        onDismiss: root.active = ""
    }
    Notifs {
        open: root.active === "notifs"
        onDismiss: root.active = ""
    }
    Mic {
        open: root.active === "mic"
        onDismiss: root.active = ""
    }
    Clip {
        open: root.active === "clip"
        onDismiss: root.active = ""
    }
    Rec {
        open: root.active === "rec"
        onDismiss: root.active = ""
    }
    Network {
        open: root.active === "network"
        onDismiss: root.active = ""
    }
    Bluetooth {
        open: root.active === "bluetooth"
        onDismiss: root.active = ""
    }
}
