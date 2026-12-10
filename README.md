# Control Center

![Control Center open over the desktop](https://raw.githubusercontent.com/pappyholt6-sudo/pholt.control-center/assets/preview.jpg)

![Control Center on the right of the desktop](https://raw.githubusercontent.com/pappyholt6-sudo/pholt.control-center/assets/desktop.jpg)

![The Control Center panel](https://raw.githubusercontent.com/pappyholt6-sudo/pholt.control-center/assets/panel.png)

![Control Center settings](https://raw.githubusercontent.com/pappyholt6-sudo/pholt.control-center/assets/settings.png)

A control center for the Omarchy shell. It opens a glass panel for Wi-Fi, Bluetooth, battery, audio, Do Not Disturb, theme, wallpaper, sound, brightness, stay awake, night light, the calendar, memory, screen capture, media, and agent usage. Wi-Fi, Bluetooth, and power modes open inside the panel.

The panel can grow from an icon at the end of the bar, or replace the center clock with a time pill. On a vertical bar the island stacks the time. The icon and the time use the bar's own foreground, so a clear bar and every theme stay readable. A hot corner is off until you turn it on, and it stays off while the screen is locked or a fullscreen window covers the bar.

## Install

```bash
omarchy plugin add https://github.com/pappyholt6-sudo/pholt.control-center --enable
```

The bar picks up the widget on its own. Put it somewhere else with:

```bash
omarchy bar put pholt.control-center --section right
```

## Use

Click the icon, or the time pill in island mode, to open the panel. Click outside it to close.

- Wi-Fi and Bluetooth open their own pages. Turn the radio on, pick a network or device, and type a Wi-Fi password when one is asked. Delete forgets a saved network or device that is not connected.
- Battery opens the power modes for the current power source.
- Theme and wallpaper list what is already installed on this computer.
- Screen capture takes a region, a window, or the whole screen.
- Agents shows the usage Omarchy has already cached, and opens the Agents panel.
- Settings, at the bottom of the panel, change where it opens, the hot corner, the layout, text size, box size, transparency, and blur.
- Hover a control and drag the dotted handle on its side to move it. Rest the pointer at the side of the panel to turn the page.

Keyboard focus follows the controls. Escape closes a password prompt, then the panel.

## Settings

These are the same controls as the settings page. `omarchy bar set` can change them too.

| Key | Values | Default | What it does |
|---|---|---|---|
| `presentation` | `corner`, `island` | `corner` | Corner opens from the top-right icon. Island replaces the center clock with a time pill. |
| `hotCorner` | `off`, `on` | `off` | Push the pointer into the top-right corner to open the panel. On the island, hovering the clock opens it. |
| `layout` | `grid`, `stack` | `grid` | Grid uses two columns. Stack uses one. |
| `textSize` | `small`, `medium`, `large` | `medium` | Label size inside the panel. |
| `boxSize` | `small`, `medium`, `large` | `medium` | Control size inside the panel. |
| `transparency` | `0`–`100` | `100` | How much of the desktop shows through. 100 is clear and 0 is solid. |
| `blur` | `0`–`100` | `0` | How much this panel frosts what shows through. 0 stays sharp. |

```bash
omarchy bar set pholt.control-center presentation island
omarchy bar set pholt.control-center hotCorner on
```

Switching to the island parks the clock in the tray. Switching back puts the clock where it was.

## Dependencies

Omarchy, with the shell running. The helpers use Python 3 from the standard library. Nothing is installed with pip, and the plugin does not download anything.

It calls the Omarchy commands for Wi-Fi, Bluetooth, brightness, power profiles, theme, wallpaper, idle, night light, notification silencing, audio output, screen capture, and moving the bar widget. Night light status comes from `omarchy-toggle-nightlight --status`. Do Not Disturb is read from Omarchy's notification quiet file and changed with `omarchy-shell notifications setDnd`. Agent usage is the local cache, and opening Agents uses `omarchy-shell shell summon`. Volume and the output list come from PipeWire. The hot corner reads the pointer with `hyprctl`. Blur adds and removes one Hyprland window rule for this panel.

## What it reads and changes

- Wi-Fi passwords are typed into the panel and handed to `omarchy-network-wifi` on standard input. The plugin does not write them to a file.
- Theme and wallpaper changes go through `omarchy theme`.
- Stay awake toggles Omarchy's idle indicator.
- Agent rows are read from Omarchy's local agent-usage cache. The plugin does not refresh that cache and does not use the network.
- Memory and load come from `/proc/meminfo` and `/proc/loadavg`.
- Layout choices are saved with the shell's plugin settings in `~/.config/omarchy/shell.json`.

## Remove

```bash
omarchy plugin remove pholt.control-center
```

That disables the widget and deletes this clone. The repository on GitHub stays.

## Tests

```bash
node --test tests/model.test.js
omarchy plugin validate .
```

## License

MIT. See [LICENSE](LICENSE).
