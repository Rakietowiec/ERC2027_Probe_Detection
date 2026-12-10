# Windows shortcuts (no Ubuntu terminal needed)

Double-click these from Windows Explorer (copy them to the Desktop if you like). They run the WSL
side for you; they assume the distro is called `Ubuntu-24.04` and CVAT is installed in `~/cvat`.

| Shortcut | What it does |
|---|---|
| `CVAT start.cmd` | Starts CVAT and opens http://localhost:8080 when it's ready (~1 min) |
| `CVAT stop.cmd` | Stops CVAT to free ~3 GB of RAM; labels are kept |
| `CVAT create login.cmd` | One-time: create your CVAT admin account (CVAT must be running) |
| `MATLAB (WSL).cmd` | Opens the WSL MATLAB R2026a desktop (the one used with the sim, ROS and ONNX) |
| `WSL stop all.cmd` | Stops CVAT and the sim and shuts WSL down, giving all its memory back to Windows |
