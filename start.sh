
#!/bin/bash
set -e

Xvfb :99 -screen 0 1280x800x24 &

until xdpyinfo -display :99 >/dev/null 2>&1; do
    sleep 1
done

x11vnc -display :99 -forever -shared \
    -localhost -nopw &

websockify --web=/usr/share/novnc/ \
    6080 localhost:5900 &

exec java \
    --module-path javafx/lib \
    --add-modules javafx.controls,javafx.fxml,javafx.swing \
    -cp "out:src:lib/*" \
    javafxapplication7.App