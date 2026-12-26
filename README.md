# Puddle

A left sidebar for the [Omarchy](https://omarchy.org) shell, modelled on [Pond Linux](https://github.com/bflycomputer/pond-interface). It is not connected with Pond, and contains none of its code or assets.

![Puddle on the left of a desktop: clock, workspace minimap, media, notifications and bar widgets](screenshots/expanded.png)

    omarchy plugin add https://github.com/AdamWorley/omarchy-puddle.git
    omarchy bar use adam.puddle   # turn it on
    omarchy bar reset             # back to the stock bar

Tried on Omarchy 4.6.3 only. It sits on the left, whatever position the stock bar has.

- **Clock**: click for the calendar.
- **Minimap**: a row per workspace, an icon per window. Click to go there, scroll to step, drag an icon to move or reorder its window, `+` opens the app grid.
- **Media**: shown while something is playing.
- **Notifications**: click for the history, right-click to silence.
- **Your bar widgets**: everything else in your `shell.json` bar layout.

`omarchy-shell puddle toggle` collapses it, for a key binding.

![Puddle collapsed to a narrow strip of icons](screenshots/collapsed.png)

## Safety

The sidebar runs inside the Omarchy shell, unsandboxed, like every shell plugin. So:

- Window titles, app ids, track names and notifications are untrusted. They are shown as plain text, cut to a fixed length, and never become part of a command.
- The commands it sends Hyprland are built in `Model.js` from checked window addresses, workspace numbers and monitor names only.
- Every list has a limit, and a burst of window events is one refresh.
- Album art loads from local files or over HTTPS, from the address the player gives. That is its only network access; the widgets it hosts have their own.

The tests feed it hostile and random input, and check that the QML keeps to these rules.

Test the logic with `node tests/model.test.js`. Report a security problem privately, under the repository's Security tab.

MIT licensed.
