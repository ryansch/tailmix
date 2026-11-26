# tailmix Menu

A macOS menu bar app for tailmix. From the menu bar you can:

- turn each profile on and off with its switch;
- see the status of each profile that is on, or has an error (peers,
  location, key expiry, or the error) on a second row, whose submenu has the
  error and routing actions;
- pick an exit node from the **Exit Node** submenu, grouped by profile and, for
  nodes that report a location such as Mullvad, by country and city;
- turn the exit node off with **None** and back on with **Last used**;
- open a profile's login page when it needs a login.

A small amber dot on a profile's badge means its key expires within 3 days;
a larger amber dot with "!" means the profile needs you to sign in. Its second
row then reads **Needs login — Log in…**, which opens the login page, or
**Waiting for sign-in link…** until tailmixd has a link. The app also posts
one notification when a key is about to expire and one when it has expired;
clicking the second opens the sign-in page, or the menu while tailmix is
still waiting for the link. macOS asks once whether to allow these
notifications. If you don't, the badges and
menu still show the same information.

It talks to `tailmixd` over its control socket (`/var/run/tailmix/tailmixd.sock`)
and reads the state every few seconds and each time the menu opens.

## Requirements

- macOS 13 or newer
- tailmix installed and running (see the main README)
- Swift 5.9 or newer, from Xcode or the Command Line Tools, to build it

## Build and install

```sh
make macos-app                         # from the repository root
cp -R "macos/TailmixMenu/build/tailmix Menu.app" /Applications/
open "/Applications/tailmix Menu.app"
```

`UNIVERSAL=1 make macos-app` builds for both Apple silicon and Intel Macs, which
needs Xcode. The app is signed ad hoc, so Gatekeeper accepts it only on the
Mac that built it. To run it on another Mac, sign it with your own identity:
`CODESIGN_IDENTITY="Developer ID Application: …"`.

Choose **Settings › Open at Login** in the menu to start it automatically.

## Permissions

Anyone can read tailmix's state. Changes need root or an *operator*. tailmixd
keeps a list of operators (user names, `uid:N`, `gid:N` or `group:NAME`) that
only root may change; see the control API section of
[docs/profile-management.md](../../docs/profile-management.md).

The first time you use the app, choose **Allow <you> to Control tailmix…** and
enter an administrator password. This adds `uid:<your uid>` to the list by
sending `PATCH /v1/operators` to the daemon socket. tailmix has no CLI command
for operators yet, so to do it in a terminal use curl:

```sh
sock=/var/run/tailmix/tailmixd.sock
curl --unix-socket $sock http://local/v1/operators
sudo curl --unix-socket $sock -X PATCH -H 'Content-Type: application/json' \
  --data "{\"add\":[\"$USER\"]}" http://local/v1/operators
sudo curl --unix-socket $sock -X DELETE http://local/v1/operators   # clear
```

## Develop

The package has two targets:

- `TailmixKit` contains the control API client, its JSON models and the menu
  model. It does not depend on AppKit, so its tests also run on Linux:
  `make macos-app-test`. The tests use Swift Testing, so they run with the
  Command Line Tools alone; Xcode isn't needed.
- `TailmixMenu` contains the AppKit status item and menu.

To use another daemon socket directory, run
`defaults write io.github.maisem.tailmix.menu SocketDirectory /path/to/dir`.
